"""Server tests: real WebSocket connections, with a fake gamepad that records calls.

The fake lets these tests run anywhere, without /dev/uinput.
"""

import asyncio
import json
import re
import subprocess
from pathlib import Path

import pytest
from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver import server
from phocon_receiver.gamepad import GamepadPool, GamepadUnavailable
from phocon_receiver.protocol import MAX_MESSAGE_BYTES, PROTOCOL_VERSION
from phocon_receiver.server import CLOSE_BUSY, CLOSE_UNAUTHORIZED, make_handler

# The pairing code these tests use. The real one is six random digits.
TEST_CODE = "246810"


class FakeGamepad:
    def __init__(self, player=1):
        self.player = player
        self.name = f"Phocon Virtual Gamepad {player}"
        self.calls = []

    def set_button(self, name, pressed):
        self.calls.append((name, pressed))

    def set_stick(self, name, x, y):
        self.calls.append((name, x, y))

    def release_all(self):
        self.calls.append("release_all")

    def close(self):
        self.calls.append("close")


def fake_pool(players=1, factory=FakeGamepad):
    """A real GamepadPool whose pads are fakes, so no /dev/uinput is needed."""
    return GamepadPool(players, factory=factory)


def calls(pool, player=1):
    """What one player's pad was told to do, or [] if it was never created."""
    pads = pool._pads
    return pads[player].calls if player in pads else []


async def start_server(pool, code=TEST_CODE, **options):
    """A real server on a free port; returns (server, url)."""
    server = await serve(
        make_handler(pool, code),
        "127.0.0.1",
        0,
        max_size=MAX_MESSAGE_BYTES,
        **options,
    )
    port = server.sockets[0].getsockname()[1]
    return server, f"ws://127.0.0.1:{port}"


def hello(code=TEST_CODE, protocol=PROTOCOL_VERSION):
    return json.dumps({"type": "hello", "protocol": protocol, "code": code})


async def pair(client, code=TEST_CODE):
    """Introduce the phone and return the receiver's reply."""
    await client.send(hello(code))
    return json.loads(await asyncio.wait_for(client.recv(), timeout=2))


async def run_session(pool, session):
    """Connect one client, pair it, run `session(client)`, clean up."""
    server, url = await start_server(pool)
    async with server:
        async with connect(url) as client:
            assert (await pair(client))["type"] == "welcome"
            result = await session(client)
        # Give the server's handler a moment to run its cleanup.
        await asyncio.sleep(0.1)
    return result


def press(name, pressed):
    return json.dumps({"type": "button", "name": name, "pressed": pressed})


def test_welcome_announces_protocol_version():
    async def scenario():
        server, url = await start_server(fake_pool())
        async with server, connect(url) as client:
            return await pair(client)

    assert asyncio.run(scenario()) == {
        "type": "welcome",
        "protocol": PROTOCOL_VERSION,
        "device": "Phocon Virtual Gamepad 1",
        "player": 1,
    }


def test_press_and_release_reach_the_gamepad():
    pool = fake_pool()

    async def session(client):
        await client.send(press("a", True))
        await client.send(press("a", False))

    asyncio.run(run_session(pool, session))
    assert calls(pool) == [("a", True), ("a", False), "release_all"]


def test_disconnect_releases_held_buttons():
    pool = fake_pool()

    async def session(client):
        await client.send(press("left", True))  # never released by the client

    asyncio.run(run_session(pool, session))
    assert calls(pool) == [("left", True), "release_all"]


def test_invalid_message_gets_error_reply_and_connection_survives():
    pool = fake_pool()

    async def session(client):
        await client.send("not json")
        reply = json.loads(await asyncio.wait_for(client.recv(), timeout=2))
        await client.send(press("b", True))
        return reply

    reply = asyncio.run(run_session(pool, session))
    assert reply == {"type": "error", "message": "message is not valid JSON"}
    assert calls(pool) == [("b", True), "release_all"]


def test_oversized_frame_closes_connection_with_1009():
    pool = fake_pool()

    async def session(client):
        await client.send("x" * (MAX_MESSAGE_BYTES + 1))
        try:
            await asyncio.wait_for(client.recv(), timeout=2)
        except ConnectionClosed as exc:
            return exc.rcvd.code

    assert asyncio.run(run_session(pool, session)) == 1009
    assert calls(pool) == ["release_all"]


def test_second_controller_is_refused_when_every_slot_is_taken():
    pool = fake_pool()

    async def scenario():
        server, url = await start_server(pool)
        async with server, connect(url) as first:
            assert (await pair(first))["type"] == "welcome"
            await first.send(press("x", True))
            async with connect(url) as second:
                await second.send(hello())  # correct code, but no slot left
                with pytest.raises(ConnectionClosed) as refused:
                    await asyncio.wait_for(second.recv(), timeout=2)
            await asyncio.sleep(0.1)
            calls_while_first_connected = list(calls(pool))
        return refused.value.rcvd.code, calls_while_first_connected

    code, recorded = asyncio.run(scenario())
    assert code == CLOSE_BUSY
    assert recorded == [("x", True)]  # the refused phone released nothing


def test_controller_slot_frees_up_after_disconnect():
    pool = fake_pool()

    async def scenario():
        server, url = await start_server(pool)
        async with server:
            for _ in range(2):
                async with connect(url) as client:
                    assert (await pair(client))["type"] == "welcome"
                await asyncio.sleep(0.1)

    asyncio.run(scenario())
    assert calls(pool) == ["release_all", "release_all"]


def masked_text_frame(text: str) -> bytes:
    """One client-to-server WebSocket text frame, built by hand.

    A client must mask its payload (RFC 6455 section 5.3): four bytes XORed
    over the data. It is not a security measure, so a fixed mask is fine.
    """
    payload = text.encode()
    assert len(payload) < 126, "only the short-frame form is implemented"
    mask = b"\x01\x02\x03\x04"
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    return b"\x81" + bytes([0x80 | len(payload)]) + mask + masked


def test_silent_client_is_dropped_by_ping_timeout():
    """A phone that vanishes without closing (no FIN, no close frame) stops
    answering pings. Simulated with a raw TCP client that completes the
    WebSocket handshake and then never reads or writes again."""
    pool = fake_pool()

    async def scenario():
        server, url = await start_server(
            pool, ping_interval=0.2, ping_timeout=0.2, close_timeout=0.2
        )
        async with server:
            port = int(url.rsplit(":", 1)[1])
            reader, writer = await asyncio.open_connection("127.0.0.1", port)
            writer.write(
                b"GET / HTTP/1.1\r\n"
                b"Host: 127.0.0.1\r\n"
                b"Upgrade: websocket\r\n"
                b"Connection: Upgrade\r\n"
                b"Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
                b"Sec-WebSocket-Version: 13\r\n\r\n"
            )
            await reader.readuntil(b"\r\n\r\n")  # 101 Switching Protocols
            # Pair by hand, then go silent: an unpaired connection would be
            # dropped for a different reason and never hold the controller.
            writer.write(masked_text_frame(hello()))
            # From here on the "phone" is silent. Wait for ping + timeout.
            await asyncio.sleep(1.0)
            recorded = list(calls(pool))
            writer.close()
        return recorded

    assert asyncio.run(scenario()) == ["release_all"]


def test_lan_addresses_lists_only_physical_interfaces(monkeypatch):
    sample = json.dumps(
        [
            {"ifname": "lo", "addr_info": [{"local": "127.0.0.1"}]},
            {"ifname": "docker0", "addr_info": [{"local": "172.17.0.1"}]},
            {"ifname": "singbox_tun", "addr_info": [{"local": "172.18.0.1"}]},
            {"ifname": "wlan0", "addr_info": [{"local": "192.168.1.42"}]},
            {"ifname": "enp3s0", "addr_info": [{"local": "10.0.0.5"}]},
        ]
    )

    def fake_run(*args, **kwargs):
        return subprocess.CompletedProcess(args, 0, stdout=sample)

    monkeypatch.setattr(server.subprocess, "run", fake_run)
    assert server.lan_addresses() == [("wlan0", "192.168.1.42"), ("enp3s0", "10.0.0.5")]


def test_lan_addresses_survives_missing_ip_command(monkeypatch):
    def missing(*args, **kwargs):
        raise FileNotFoundError("ip")

    monkeypatch.setattr(server.subprocess, "run", missing)
    assert server.lan_addresses() == []


# ------------------------------------------------------------ milestone 9


@pytest.fixture
def instant_rejection(monkeypatch):
    """Drop the anti-guessing pause so the tests stay fast."""
    monkeypatch.setattr(server, "WRONG_CODE_DELAY", 0)


def closing_code(excinfo) -> int:
    return excinfo.value.rcvd.code


def test_a_wrong_code_is_rejected_and_touches_nothing(instant_rejection):
    pool = fake_pool()

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as client:
            await client.send(hello(code="999999"))
            reply = json.loads(await asyncio.wait_for(client.recv(), timeout=2))
            with pytest.raises(ConnectionClosed) as closed:
                await asyncio.wait_for(client.recv(), timeout=2)
        return reply, closing_code(closed)

    reply, code = asyncio.run(scenario())
    assert reply == {"type": "error", "message": "wrong pairing code"}
    assert code == CLOSE_UNAUTHORIZED
    # Never paired, so it never had buttons to release.
    assert calls(pool) == []


def test_the_right_code_is_accepted_whatever_the_wrong_ones_did(instant_rejection):
    """A failed attempt must not lock out the phone that knows the code."""
    pool = fake_pool()

    async def scenario():
        srv, url = await start_server(pool)
        async with srv:
            for guess in ("000000", "123456", "246811"):
                async with connect(url) as guesser:
                    await guesser.send(hello(code=guess))
                    rejection = await asyncio.wait_for(guesser.recv(), timeout=2)
                    assert json.loads(rejection)["type"] == "error"
                    with pytest.raises(ConnectionClosed):
                        await asyncio.wait_for(guesser.recv(), timeout=2)
            async with connect(url) as phone:
                return await pair(phone)

    assert asyncio.run(scenario())["type"] == "welcome"


def test_pressing_a_button_before_the_hello_is_refused():
    pool = fake_pool()

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as client:
            await client.send(press("a", True))
            reply = json.loads(await asyncio.wait_for(client.recv(), timeout=2))
            with pytest.raises(ConnectionClosed) as closed:
                await asyncio.wait_for(client.recv(), timeout=2)
        return reply, closing_code(closed)

    reply, code = asyncio.run(scenario())
    assert reply == {
        "type": "error",
        "message": "the first message must be a hello",
    }
    assert code == CLOSE_UNAUTHORIZED
    assert calls(pool) == []


def test_a_phone_that_never_says_hello_is_dropped(monkeypatch):
    monkeypatch.setattr(server, "HELLO_TIMEOUT", 0.2)

    async def scenario():
        srv, url = await start_server(fake_pool())
        async with srv, connect(url) as client:
            with pytest.raises(ConnectionClosed) as closed:
                await asyncio.wait_for(client.recv(), timeout=2)
        return closing_code(closed)

    assert asyncio.run(scenario()) == CLOSE_UNAUTHORIZED


def test_a_silent_stranger_does_not_occupy_the_controller_slot(monkeypatch):
    """The slot is claimed after pairing, not when the socket opens.

    Otherwise anyone on the network could keep the real phone out by
    opening a connection and saying nothing.
    """
    monkeypatch.setattr(server, "HELLO_TIMEOUT", 5)
    pool = fake_pool()

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as stranger:
            assert stranger  # connected, and silent from here on
            async with connect(url) as phone:
                return await pair(phone)

    assert asyncio.run(scenario())["type"] == "welcome"


def test_an_app_speaking_another_protocol_is_told_so():
    async def scenario():
        srv, url = await start_server(fake_pool())
        async with srv, connect(url) as client:
            await client.send(hello(protocol=PROTOCOL_VERSION + 1))
            return json.loads(await asyncio.wait_for(client.recv(), timeout=2))

    message = asyncio.run(scenario())["message"]
    assert f"receiver speaks protocol {PROTOCOL_VERSION}" in message
    assert f"app speaks {PROTOCOL_VERSION + 1}" in message


def test_without_pairing_any_code_is_accepted():
    """--no-pairing still needs the hello: it carries the protocol version."""

    async def scenario():
        srv, url = await start_server(fake_pool(), code=None)
        async with srv, connect(url) as client:
            return await pair(client, code="")

    assert asyncio.run(scenario())["type"] == "welcome"


# ----------------------------------------------------------- milestone 13


def test_two_phones_get_two_gamepads():
    """The point of the milestone: both play, each on its own pad."""
    pool = fake_pool(players=2)

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as one, connect(url) as two:
            first = await pair(one)
            second = await pair(two)
            await one.send(press("a", True))
            await two.send(press("b", True))
            await asyncio.sleep(0.1)
            return first, second, list(calls(pool, 1)), list(calls(pool, 2))

    first, second, pad_one, pad_two = asyncio.run(scenario())
    assert (first["player"], second["player"]) == (1, 2)
    assert first["device"] == "Phocon Virtual Gamepad 1"
    assert second["device"] == "Phocon Virtual Gamepad 2"
    # Neither phone's button landed on the other's pad.
    assert pad_one == [("a", True)]
    assert pad_two == [("b", True)]


def test_one_phone_leaving_does_not_disturb_the_other():
    """Player 2 quitting must not release player 1's buttons."""
    pool = fake_pool(players=2)

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as one:
            assert (await pair(one))["player"] == 1
            await one.send(press("up", True))
            async with connect(url) as two:
                assert (await pair(two))["player"] == 2
                await two.send(press("down", True))
            await asyncio.sleep(0.1)  # player 2 is gone
            return list(calls(pool, 1)), list(calls(pool, 2))

    pad_one, pad_two = asyncio.run(scenario())
    assert pad_one == [("up", True)]  # still held, nothing released
    assert pad_two == [("down", True), "release_all"]


def test_the_lowest_free_slot_is_reused_rather_than_a_new_one():
    """Player 1 reconnecting gets pad 1 back, so the game keeps its mapping."""
    pool = fake_pool(players=4)

    async def scenario():
        srv, url = await start_server(pool)
        async with srv:
            async with connect(url) as one:
                assert (await pair(one))["player"] == 1
            await asyncio.sleep(0.1)
            async with connect(url) as again:
                return (await pair(again))["player"], len(pool._pads)

    player, pads_created = asyncio.run(scenario())
    assert (player, pads_created) == (1, 1)


def test_the_player_after_the_last_slot_is_refused():
    pool = fake_pool(players=2)

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as one, connect(url) as two:
            assert (await pair(one))["player"] == 1
            assert (await pair(two))["player"] == 2
            async with connect(url) as three:
                await three.send(hello())
                with pytest.raises(ConnectionClosed) as refused:
                    await asyncio.wait_for(three.recv(), timeout=2)
            return refused.value.rcvd

    closed = asyncio.run(scenario())
    assert closed.code == CLOSE_BUSY
    assert closed.reason == "all 2 controller slots are in use"


def test_a_phone_is_turned_away_when_the_kernel_refuses_a_new_pad():
    """Slot 2 exists, but the device cannot be created: say so, do not crash."""

    def flaky(player):
        if player == 1:
            return FakeGamepad(player)
        raise GamepadUnavailable("no more devices")

    pool = fake_pool(players=2, factory=flaky)

    async def scenario():
        srv, url = await start_server(pool)
        async with srv, connect(url) as one:
            assert (await pair(one))["player"] == 1
            async with connect(url) as two:
                await two.send(hello())
                reply = json.loads(await asyncio.wait_for(two.recv(), timeout=2))
                with pytest.raises(ConnectionClosed) as refused:
                    await asyncio.wait_for(two.recv(), timeout=2)
            await asyncio.sleep(0.1)
            return reply, refused.value.rcvd.code, list(calls(pool, 1))

    reply, code, pad_one = asyncio.run(scenario())
    assert reply == {"type": "error", "message": "the PC could not add a gamepad"}
    assert code == CLOSE_BUSY
    assert pad_one == []  # player 1 is untouched, still playing


# ----------------------------------------------------------- milestone 14


def test_a_named_host_is_the_only_address_offered():
    assert server.reachable_addresses("192.168.1.42") == ["192.168.1.42"]


def test_listening_everywhere_offers_every_physical_address(monkeypatch):
    monkeypatch.setattr(
        server,
        "lan_addresses",
        lambda: [("wlan0", "192.168.1.42"), ("en0", "10.0.0.5")],
    )
    assert server.reachable_addresses("0.0.0.0") == ["192.168.1.42", "10.0.0.5"]


def test_the_invitation_prints_the_link_and_a_qr_code(capsys):
    server.show_invitation("192.168.1.42", 8765, "636512")
    printed = capsys.readouterr().out
    assert "phocon://192.168.1.42:8765?code=636512" in printed
    assert "█" in printed


def test_a_qr_code_that_cannot_be_drawn_is_not_fatal(monkeypatch, capsys):
    """The address still has to reach the user if the drawing fails."""

    def broken(_):
        raise RuntimeError("no encoder")

    monkeypatch.setattr(server, "qr_lines", broken)
    server.show_invitation("192.168.1.42", 8765, "636512")
    assert "█" not in capsys.readouterr().out


def test_default_port_matches_the_app():
    """The two halves of Phocon must agree on the port they assume.

    The app's default is what its three fields start with, and the receiver's
    is what it listens on when nobody says otherwise. When they disagree, a
    first-time user types the right address into a receiver that is not
    there. Read from the Dart source rather than duplicated here, so that
    changing one side without the other fails rather than drifts.
    """
    protocol_dart = (
        Path(__file__).resolve().parents[2] / "app" / "lib" / "protocol.dart"
    )
    found = re.search(
        r"^const int defaultPort = (\d+);", protocol_dart.read_text(), re.MULTILINE
    )
    assert found, "defaultPort not found in app/lib/protocol.dart"
    assert int(found.group(1)) == server.DEFAULT_PORT
