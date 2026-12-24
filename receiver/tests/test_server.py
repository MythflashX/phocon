"""Server tests: real WebSocket connections, with a fake gamepad that records calls.

The fake lets these tests run anywhere, without /dev/uinput.
"""

import asyncio
import json
import subprocess

import pytest
from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver import server
from phocon_receiver.protocol import MAX_MESSAGE_BYTES, PROTOCOL_VERSION
from phocon_receiver.server import CLOSE_BUSY, CLOSE_UNAUTHORIZED, make_handler

# The pairing code these tests use. The real one is six random digits.
TEST_CODE = "246810"


class FakeGamepad:
    def __init__(self):
        self.calls = []

    def set_button(self, name, pressed):
        self.calls.append((name, pressed))

    def set_stick(self, name, x, y):
        self.calls.append((name, x, y))

    def release_all(self):
        self.calls.append("release_all")


async def start_server(gamepad, code=TEST_CODE, **options):
    """A real server on a free port; returns (server, url)."""
    server = await serve(
        make_handler(gamepad, code),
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


async def run_session(gamepad, session):
    """Connect one client, pair it, run `session(client)`, clean up."""
    server, url = await start_server(gamepad)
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
        server, url = await start_server(FakeGamepad())
        async with server, connect(url) as client:
            return await pair(client)

    assert asyncio.run(scenario()) == {
        "type": "welcome",
        "protocol": PROTOCOL_VERSION,
        "device": "Phocon Virtual Gamepad",
    }


def test_press_and_release_reach_the_gamepad():
    pad = FakeGamepad()

    async def session(client):
        await client.send(press("a", True))
        await client.send(press("a", False))

    asyncio.run(run_session(pad, session))
    assert pad.calls == [("a", True), ("a", False), "release_all"]


def test_disconnect_releases_held_buttons():
    pad = FakeGamepad()

    async def session(client):
        await client.send(press("left", True))  # never released by the client

    asyncio.run(run_session(pad, session))
    assert pad.calls == [("left", True), "release_all"]


def test_invalid_message_gets_error_reply_and_connection_survives():
    pad = FakeGamepad()

    async def session(client):
        await client.send("not json")
        reply = json.loads(await asyncio.wait_for(client.recv(), timeout=2))
        await client.send(press("b", True))
        return reply

    reply = asyncio.run(run_session(pad, session))
    assert reply == {"type": "error", "message": "message is not valid JSON"}
    assert pad.calls == [("b", True), "release_all"]


def test_oversized_frame_closes_connection_with_1009():
    pad = FakeGamepad()

    async def session(client):
        await client.send("x" * (MAX_MESSAGE_BYTES + 1))
        try:
            await asyncio.wait_for(client.recv(), timeout=2)
        except ConnectionClosed as exc:
            return exc.rcvd.code

    assert asyncio.run(run_session(pad, session)) == 1009
    assert pad.calls == ["release_all"]


def test_second_controller_is_refused_and_first_keeps_its_buttons():
    pad = FakeGamepad()

    async def scenario():
        server, url = await start_server(pad)
        async with server, connect(url) as first:
            assert (await pair(first))["type"] == "welcome"
            await first.send(press("x", True))
            async with connect(url) as second:
                await second.send(hello())  # correct code, but too late
                with pytest.raises(ConnectionClosed) as refused:
                    await asyncio.wait_for(second.recv(), timeout=2)
            await asyncio.sleep(0.1)
            calls_while_first_connected = list(pad.calls)
        return refused.value.rcvd.code, calls_while_first_connected

    code, calls = asyncio.run(scenario())
    assert code == CLOSE_BUSY
    assert calls == [("x", True)]  # the refused phone released nothing


def test_controller_slot_frees_up_after_disconnect():
    pad = FakeGamepad()

    async def scenario():
        server, url = await start_server(pad)
        async with server:
            for _ in range(2):
                async with connect(url) as client:
                    assert (await pair(client))["type"] == "welcome"
                await asyncio.sleep(0.1)

    asyncio.run(scenario())
    assert pad.calls == ["release_all", "release_all"]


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
    pad = FakeGamepad()

    async def scenario():
        server, url = await start_server(
            pad, ping_interval=0.2, ping_timeout=0.2, close_timeout=0.2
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
            calls = list(pad.calls)
            writer.close()
        return calls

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
    pad = FakeGamepad()

    async def scenario():
        srv, url = await start_server(pad)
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
    assert pad.calls == []


def test_the_right_code_is_accepted_whatever_the_wrong_ones_did(instant_rejection):
    """A failed attempt must not lock out the phone that knows the code."""
    pad = FakeGamepad()

    async def scenario():
        srv, url = await start_server(pad)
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
    pad = FakeGamepad()

    async def scenario():
        srv, url = await start_server(pad)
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
    assert pad.calls == []


def test_a_phone_that_never_says_hello_is_dropped(monkeypatch):
    monkeypatch.setattr(server, "HELLO_TIMEOUT", 0.2)

    async def scenario():
        srv, url = await start_server(FakeGamepad())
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
    pad = FakeGamepad()

    async def scenario():
        srv, url = await start_server(pad)
        async with srv, connect(url) as stranger:
            assert stranger  # connected, and silent from here on
            async with connect(url) as phone:
                return await pair(phone)

    assert asyncio.run(scenario())["type"] == "welcome"


def test_an_app_speaking_another_protocol_is_told_so():
    async def scenario():
        srv, url = await start_server(FakeGamepad())
        async with srv, connect(url) as client:
            await client.send(hello(protocol=PROTOCOL_VERSION + 1))
            return json.loads(await asyncio.wait_for(client.recv(), timeout=2))

    message = asyncio.run(scenario())["message"]
    assert f"receiver speaks protocol {PROTOCOL_VERSION}" in message
    assert f"app speaks {PROTOCOL_VERSION + 1}" in message


def test_without_pairing_any_code_is_accepted():
    """--no-pairing still needs the hello: it carries the protocol version."""

    async def scenario():
        srv, url = await start_server(FakeGamepad(), code=None)
        async with srv, connect(url) as client:
            return await pair(client, code="")

    assert asyncio.run(scenario())["type"] == "welcome"
