"""Milestone 2 tests: talk to the real kernel through /dev/uinput.

These are skipped automatically on machines where /dev/uinput is not writable,
so they prove kernel behaviour only where they actually run.
"""

import os
import select
import time

import pytest
from evdev import InputDevice, ecodes

from phocon_receiver.gamepad import BUTTON_CODES, DEVICE_NAME, VirtualGamepad

pytestmark = pytest.mark.skipif(
    not os.access("/dev/uinput", os.W_OK), reason="/dev/uinput is not writable"
)


def read_key_events(device: InputDevice, count: int, timeout: float = 2.0):
    """Collect `count` EV_KEY events as (code, value) pairs, or fail after `timeout`."""
    events = []
    deadline = time.monotonic() + timeout
    while len(events) < count and time.monotonic() < deadline:
        ready, _, _ = select.select([device.fd], [], [], 0.1)
        if ready:
            events += [
                (e.code, e.value) for e in device.read() if e.type == ecodes.EV_KEY
            ]
    return events


def test_device_exposes_all_buttons():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        assert reader.name == DEVICE_NAME
        assert sorted(reader.capabilities()[ecodes.EV_KEY]) == sorted(
            BUTTON_CODES.values()
        )
        reader.close()


def test_press_and_release_reach_the_kernel():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_button("a", True)
        pad.set_button("a", False)
        assert read_key_events(reader, 2) == [(ecodes.BTN_A, 1), (ecodes.BTN_A, 0)]
        reader.close()


def test_start_and_select_reach_the_kernel():
    """Milestone 7: the two menu keys are ordinary EV_KEY buttons."""
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_button("start", True)
        pad.set_button("start", False)
        pad.set_button("select", True)
        pad.set_button("select", False)
        assert read_key_events(reader, 4) == [
            (ecodes.BTN_START, 1),
            (ecodes.BTN_START, 0),
            (ecodes.BTN_SELECT, 1),
            (ecodes.BTN_SELECT, 0),
        ]
        reader.close()


def test_release_all_releases_only_held_buttons():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_button("y", True)
        pad.set_button("left", True)
        pad.release_all()
        events = read_key_events(reader, 4)
        assert events[:2] == [(ecodes.BTN_Y, 1), (ecodes.BTN_DPAD_LEFT, 1)]
        assert sorted(events[2:]) == sorted(
            [(ecodes.BTN_Y, 0), (ecodes.BTN_DPAD_LEFT, 0)]
        )
        reader.close()
