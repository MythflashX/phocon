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

from phocon_receiver.gamepad import DEVICE_NAME

pytestmark = pytest.mark.skipif(
    not os.access("/dev/uinput", os.W_OK), reason="/dev/uinput is not writable"
)


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def start_receiver(port: int) -> subprocess.Popen:
    process = subprocess.Popen(
        [sys.executable, "-m", "phocon_receiver", "--host", "127.0.0.1"]
        + ["--port", str(port)],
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


def open_gamepad() -> InputDevice:
    for path in list_devices():
        device = InputDevice(path)
        if device.name == DEVICE_NAME:
            return device
        device.close()
    raise RuntimeError("Phocon gamepad not found")


class KeyRecorder(threading.Thread):
    """Records EV_KEY events until the device disappears.

    Reading must happen while the device exists: once it is destroyed, the
    kernel answers ENODEV even if unread events were still queued.
    """

    def __init__(self, device: InputDevice):
        super().__init__(daemon=True)
        self.device = device
        self.events: list[tuple[int, int]] = []

    def run(self) -> None:
        try:
            for event in self.device.read_loop():
                if event.type == ecodes.EV_KEY:
                    self.events.append((event.code, event.value))
        except OSError:  # ENODEV: the receiver exited and removed the device
            pass


def test_sigterm_releases_held_buttons_and_exits_cleanly():
    port = free_port()
    receiver = start_receiver(port)
    try:
        recorder = KeyRecorder(open_gamepad())
        recorder.start()

        async def hold_a():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert json.loads(await client.recv())["type"] == "welcome"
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
        recorder = KeyRecorder(open_gamepad())
        recorder.start()

        async def press_menu_keys():
            async with connect(f"ws://127.0.0.1:{port}") as client:
                assert json.loads(await client.recv())["type"] == "welcome"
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
