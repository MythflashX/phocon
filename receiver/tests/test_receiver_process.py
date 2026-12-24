"""End-to-end tests of the real receiver process with the real virtual gamepad.

Skipped where /dev/uinput is not writable. These are the closest automated
check of what a user runs: `python -m phocon_receiver`.
"""

import asyncio
import json
import os
import signal
import socket
import subprocess
import sys
import threading
import time

import pytest
from evdev import InputDevice, ecodes, list_devices
from websockets.asyncio.client import connect

from phocon_receiver.gamepad import device_name, scale_axis
from phocon_receiver.protocol import PROTOCOL_VERSION
from phocon_receiver.server import CLOSE_BUSY, CLOSE_UNAUTHORIZED

# A fixed code keeps these tests away from the user's own saved one.
TEST_CODE = "135791"

pytestmark = pytest.mark.skipif(
    not os.access("/dev/uinput", os.W_OK), reason="/dev/uinput is not writable"
)


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def start_receiver(port: int, *extra: str) -> subprocess.Popen:
    process = subprocess.Popen(
        [sys.executable, "-m", "phocon_receiver", "--host", "127.0.0.1"]
        + ["--port", str(port), "--code", TEST_CODE, *extra],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.2).close()
            return process
        except OSError:
            time.sleep(0.05)
    process.kill()
    raise RuntimeError("receiver did not start:\n" + process.communicate()[0])


async def pair(client) -> dict:
    """Send the hello the app sends, and return the receiver's welcome."""
    await client.send(
        json.dumps({"type": "hello", "protocol": PROTOCOL_VERSION, "code": TEST_CODE})
    )
    return json.loads(await client.recv())


def open_gamepad(player: int = 1) -> InputDevice:
    for path in list_devices():
        device = InputDevice(path)
        if device.name == device_name(player):
            return device
        device.close()
    raise RuntimeError(f"Phocon gamepad {player} not found")


class EventRecorder(threading.Thread):
    """Records events of one type (buttons or axes) until the device disappears.

    Reading must happen while the device exists: once it is destroyed, the
    kernel answers ENODEV even if unread events were still queued.
    """

    def __init__(self, device: InputDevice, event_type: int = ecodes.EV_KEY):
        super().__init__(daemon=True)
        self.device = device
        self.event_type = event_type
        self.events: list[tuple[int, int]] = []

    def run(self) -> None:
        try:
            for event in self.device.read_loop():
                if event.type == self.event_type:
                    self.events.append((event.code, event.value))
        except OSError:  # ENODEV: the receiver exited and removed the device
            pass


def test_sigterm_releases_held_buttons_and_exits_cleanly():
    port = free_port()
    receiver = start_receiver(port)
    try:
        recorder = EventRecorder(open_gamepad())
        recorder.start()

        async def hold_a():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert (await pair(client))["type"] == "welcome"
                await client.send(
                    json.dumps({"type": "button", "name": "a", "pressed": True})
                )
                await asyncio.sleep(0.2)
                receiver.send_signal(signal.SIGTERM)  # stop while A is held
                await client.wait_closed()

        asyncio.run(hold_a())
        assert receiver.wait(timeout=5) == 0
        recorder.join(timeout=2)
        assert recorder.events == [(ecodes.BTN_A, 1), (ecodes.BTN_A, 0)]
    finally:
        receiver.kill()
    assert "stopped" in receiver.communicate()[0]


def test_menu_keys_travel_from_websocket_to_kernel():
    """Milestone 7, end to end: START and SELECT over the wire, as the app sends them.

    This is the check the author cannot do by hand without a phone.
    """
    port = free_port()
    receiver = start_receiver(port)
    try:
        recorder = EventRecorder(open_gamepad())
        recorder.start()

        async def press_menu_keys():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert (await pair(client))["type"] == "welcome"
                for name in ("start", "select"):
                    for pressed in (True, False):
                        await client.send(
                            json.dumps(
                                {"type": "button", "name": name, "pressed": pressed}
                            )
                        )
                await asyncio.sleep(0.3)  # let the events reach the reader

        asyncio.run(press_menu_keys())
        assert recorder.events == [
            (ecodes.BTN_START, 1),
            (ecodes.BTN_START, 0),
            (ecodes.BTN_SELECT, 1),
            (ecodes.BTN_SELECT, 0),
        ]
    finally:
        receiver.kill()


def test_shoulders_travel_from_websocket_to_kernel():
    """Milestone 11, end to end: the four shoulder keys over the wire.

    L2 and R2 are buttons here, and SDL turns them into full-scale trigger
    axes on the other side; this test checks only the kernel half.
    """
    port = free_port()
    receiver = start_receiver(port)
    try:
        recorder = EventRecorder(open_gamepad())
        recorder.start()

        async def press_shoulders():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert (await pair(client))["type"] == "welcome"
                for name in ("l1", "r1", "l2", "r2"):
                    for pressed in (True, False):
                        await client.send(
                            json.dumps(
                                {"type": "button", "name": name, "pressed": pressed}
                            )
                        )
                await asyncio.sleep(0.3)  # let the events reach the reader

        asyncio.run(press_shoulders())
        assert recorder.events == [
            (ecodes.BTN_TL, 1),
            (ecodes.BTN_TL, 0),
            (ecodes.BTN_TR, 1),
            (ecodes.BTN_TR, 0),
            (ecodes.BTN_TL2, 1),
            (ecodes.BTN_TL2, 0),
            (ecodes.BTN_TR2, 1),
            (ecodes.BTN_TR2, 0),
        ]
    finally:
        receiver.kill()


def test_a_stick_is_centred_when_the_phone_disconnects():
    """Milestone 8, end to end: a deflected stick must not survive the phone.

    A stuck stick is worse than a stuck button: the character would keep
    walking with nothing on screen to explain it.
    """
    port = free_port()
    receiver = start_receiver(port)
    try:
        recorder = EventRecorder(open_gamepad(), ecodes.EV_ABS)
        recorder.start()

        async def push_and_vanish():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert (await pair(client))["type"] == "welcome"
                await client.send(
                    json.dumps({"type": "stick", "name": "left", "x": -1.0, "y": 0.5})
                )
                await asyncio.sleep(0.2)
            await asyncio.sleep(0.3)  # the close reaches the receiver

        asyncio.run(push_and_vanish())
        assert recorder.events == [
            (ecodes.ABS_X, -scale_axis(1.0)),
            (ecodes.ABS_Y, scale_axis(0.5)),
            (ecodes.ABS_X, 0),
            (ecodes.ABS_Y, 0),
        ]
    finally:
        receiver.kill()


def test_the_real_receiver_prints_its_code_and_refuses_a_wrong_one():
    """Milestone 9, end to end, against the program a user actually runs."""
    port = free_port()
    receiver = start_receiver(port)
    try:

        async def guess_wrong():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                await client.send(
                    json.dumps(
                        {
                            "type": "hello",
                            "protocol": PROTOCOL_VERSION,
                            "code": "000000",
                        }
                    )
                )
                reply = json.loads(await client.recv())
                await client.wait_closed()
                return reply, client.close_code

        reply, close_code = asyncio.run(guess_wrong())
        assert reply == {"type": "error", "message": "wrong pairing code"}
        assert close_code == CLOSE_UNAUTHORIZED
    finally:
        receiver.kill()
    # The code is printed grouped, so it can be read off the screen.
    assert "135 791" in receiver.communicate()[0]


def test_busy_port_is_reported_without_a_traceback():
    port = free_port()
    with socket.socket() as blocker:
        blocker.bind(("127.0.0.1", port))
        blocker.listen()
        result = subprocess.run(
            [sys.executable, "-m", "phocon_receiver", "--host", "127.0.0.1"]
            + ["--port", str(port)],
            capture_output=True,
            text=True,
            timeout=10,
        )
    assert result.returncode == 1
    assert "cannot listen on 127.0.0.1" in result.stderr
    assert "Traceback" not in result.stderr


# ----------------------------------------------------------- milestone 13


def test_two_phones_drive_two_real_gamepads_at_once():
    """The whole point, end to end: two WebSockets, two devices in /dev/input.

    Player 2's pad only exists once the second phone has connected, so it is
    opened after the handshake rather than before.
    """
    port = free_port()
    receiver = start_receiver(port, "--players", "2")
    try:
        first = EventRecorder(open_gamepad(1))
        first.start()
        recorders = [first]

        async def both_play():
            url = f"ws://127.0.0.1:{port}"
            async with connect(url) as one, connect(url) as two:
                assert (await pair(one))["player"] == 1
                assert (await pair(two))["player"] == 2
                second = EventRecorder(open_gamepad(2))
                second.start()
                recorders.append(second)
                await one.send(
                    json.dumps({"type": "button", "name": "a", "pressed": True})
                )
                await two.send(
                    json.dumps({"type": "button", "name": "b", "pressed": True})
                )
                await asyncio.sleep(0.3)

        asyncio.run(both_play())
        time.sleep(0.3)  # let the release-on-disconnect events arrive
        receiver.send_signal(signal.SIGTERM)
        assert receiver.wait(timeout=5) == 0
        for recorder in recorders:
            recorder.join(timeout=2)
        # Each press landed on its own device, and on no other.
        assert first.events == [(ecodes.BTN_A, 1), (ecodes.BTN_A, 0)]
        assert recorders[1].events == [(ecodes.BTN_B, 1), (ecodes.BTN_B, 0)]
    finally:
        receiver.kill()


def test_a_third_phone_is_turned_away_from_a_two_player_receiver():
    port = free_port()
    receiver = start_receiver(port, "--players", "2")
    try:

        async def three_try():
            url = f"ws://127.0.0.1:{port}"
            async with connect(url) as one, connect(url) as two:
                assert (await pair(one))["player"] == 1
                assert (await pair(two))["player"] == 2
                async with connect(url) as three:
                    await three.send(
                        json.dumps(
                            {
                                "type": "hello",
                                "protocol": PROTOCOL_VERSION,
                                "code": TEST_CODE,
                            }
                        )
                    )
                    try:
                        await asyncio.wait_for(three.recv(), timeout=2)
                    except Exception as exc:  # ConnectionClosedError
                        return exc.rcvd.code, exc.rcvd.reason
            raise AssertionError("the third phone was not turned away")

        assert asyncio.run(three_try()) == (
            CLOSE_BUSY,
            "all 2 controller slots are in use",
        )
        receiver.send_signal(signal.SIGTERM)
        assert receiver.wait(timeout=5) == 0
    finally:
        receiver.kill()
