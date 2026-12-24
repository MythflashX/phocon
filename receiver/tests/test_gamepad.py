"""Milestone 2 tests: talk to the real kernel through /dev/uinput.

These are skipped automatically on machines where /dev/uinput is not writable,
so they prove kernel behaviour only where they actually run.
"""

import os
import select
import time

import pytest
from evdev import InputDevice, ecodes

from phocon_receiver.gamepad import (
    AXIS_MAX,
    AXIS_MIN,
    BUTTON_CODES,
    DEVICE_NAME,
    STICK_AXES,
    VirtualGamepad,
    device_name,
    scale_axis,
)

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


def read_abs_events(device: InputDevice, count: int, timeout: float = 2.0):
    """Collect `count` EV_ABS events as (code, value) pairs, or fail after `timeout`."""
    events = []
    deadline = time.monotonic() + timeout
    while len(events) < count and time.monotonic() < deadline:
        ready, _, _ = select.select([device.fd], [], [], 0.1)
        if ready:
            events += [
                (e.code, e.value) for e in device.read() if e.type == ecodes.EV_ABS
            ]
    return events


def test_device_exposes_all_buttons():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        assert reader.name == device_name(1)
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


def test_the_shoulders_reach_the_kernel():
    """Milestone 11: bumpers and triggers, as buttons rather than axes."""
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        for name in ("l1", "r1", "l2", "r2"):
            pad.set_button(name, True)
            pad.set_button(name, False)
        assert read_key_events(reader, 8) == [
            (ecodes.BTN_TL, 1),
            (ecodes.BTN_TL, 0),
            (ecodes.BTN_TR, 1),
            (ecodes.BTN_TR, 0),
            (ecodes.BTN_TL2, 1),
            (ecodes.BTN_TL2, 0),
            (ecodes.BTN_TR2, 1),
            (ecodes.BTN_TR2, 0),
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


# ------------------------------------------------------------ milestone 8


def test_scale_axis_covers_the_kernel_range():
    assert scale_axis(0.0) == 0
    assert scale_axis(1.0) == AXIS_MAX
    assert scale_axis(-1.0) == -AXIS_MAX
    # Out-of-range values cannot escape the signed 16-bit range, whatever
    # the phone sends.
    assert scale_axis(9.0) == AXIS_MAX
    assert scale_axis(-9.0) == AXIS_MIN


def test_device_exposes_both_sticks_with_the_expected_range():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        axes = dict(reader.capabilities()[ecodes.EV_ABS])
        expected = [code for pair in STICK_AXES.values() for code in pair]
        assert sorted(axes) == sorted(expected)
        for info in axes.values():
            assert (info.min, info.max) == (AXIS_MIN, AXIS_MAX)
            # No kernel-side smoothing or dead zone: the phone decides.
            assert (info.fuzz, info.flat) == (0, 0)
        reader.close()


def test_a_stick_position_reaches_the_kernel_on_both_axes():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_stick("right", 1.0, -0.5)
        assert read_abs_events(reader, 2) == [
            (ecodes.ABS_RX, AXIS_MAX),
            (ecodes.ABS_RY, scale_axis(-0.5)),
        ]
        reader.close()


def test_release_all_centres_a_deflected_stick():
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_stick("left", -1.0, 1.0)
        pad.release_all()
        events = read_abs_events(reader, 4)
        assert events == [
            (ecodes.ABS_X, -AXIS_MAX),
            (ecodes.ABS_Y, AXIS_MAX),
            (ecodes.ABS_X, 0),
            (ecodes.ABS_Y, 0),
        ]
        reader.close()


def test_an_axis_write_that_changes_nothing_produces_no_event():
    """The kernel drops an EV_ABS write equal to the axis's current value.

    Two things follow. A centred stick costs nothing even if the phone keeps
    repeating "centre", and release_all has nothing to undo for a stick that
    was never deflected.
    """
    with VirtualGamepad() as pad:
        reader = InputDevice(pad.device_path)
        pad.set_stick("left", 0.0, 0.0)  # the axes are already at 0
        pad.set_button("a", True)
        pad.release_all()
        assert read_abs_events(reader, 1, timeout=0.5) == []
        reader.close()


# ----------------------------------------------------------- milestone 13


def test_each_player_gets_a_separate_device_with_its_own_name():
    """Two pads, two /dev/input nodes, two names a game can tell apart."""
    with VirtualGamepad(1) as one, VirtualGamepad(2) as two:
        first = InputDevice(one.device_path)
        second = InputDevice(two.device_path)
        assert one.device_path != two.device_path
        assert (first.name, second.name) == (
            f"{DEVICE_NAME} 1",
            f"{DEVICE_NAME} 2",
        )
        # A press on one pad is not visible on the other.
        one.set_button("a", True)
        assert read_key_events(first, 1) == [(ecodes.BTN_A, 1)]
        assert read_key_events(second, 1, timeout=0.3) == []
        first.close()
        second.close()
