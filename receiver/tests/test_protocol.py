"""Validation tests: every way a message can be wrong must raise ProtocolError."""

import json

import pytest

from phocon_receiver.protocol import (
    MAX_MESSAGE_BYTES,
    ButtonMessage,
    ProtocolError,
    StickMessage,
    parse_message,
)


def button(**fields) -> str:
    message = {"type": "button", "name": "a", "pressed": True}
    message.update(fields)
    return json.dumps(message)


@pytest.mark.parametrize(
    "name",
    [
        "a",
        "b",
        "x",
        "y",
        "up",
        "down",
        "left",
        "right",
        "start",
        "select",
        "l1",
        "r1",
        "l2",
        "r2",
    ],
)
@pytest.mark.parametrize("pressed", [True, False])
def test_accepts_every_known_button(name, pressed):
    assert parse_message(button(name=name, pressed=pressed)) == ButtonMessage(
        name, pressed
    )


@pytest.mark.parametrize(
    "raw",
    [
        "not json",
        "{",
        "[]",
        '"a string"',
        "42",
        "null",
        json.dumps({"type": "jump", "name": "a", "pressed": True}),
        json.dumps({"name": "a", "pressed": True}),
        json.dumps({"type": "button", "pressed": True}),
        json.dumps({"type": "button", "name": "a"}),
        button(extra="field"),
        button(name="l3"),
        button(name="A"),
        button(name=""),
        button(name=None),
        button(name=["a"]),
        button(pressed=1),
        button(pressed=0),
        button(pressed="true"),
        button(pressed=None),
    ],
)
def test_rejects_invalid_messages(raw):
    with pytest.raises(ProtocolError):
        parse_message(raw)


def test_rejects_binary_frames():
    with pytest.raises(ProtocolError):
        parse_message(button().encode())


def test_rejects_oversized_messages():
    padding = " " * MAX_MESSAGE_BYTES  # valid JSON whitespace, but too long
    with pytest.raises(ProtocolError, match="too large"):
        parse_message(button() + padding)


def test_error_text_does_not_echo_input():
    with pytest.raises(ProtocolError) as info:
        parse_message(button(name="<script>"))
    assert "<script>" not in str(info.value)


# ------------------------------------------------------------ milestone 8


def stick(**fields) -> str:
    message = {"type": "stick", "name": "left", "x": 0.0, "y": 0.0}
    message.update(fields)
    return json.dumps(message)


@pytest.mark.parametrize("name", ["left", "right"])
@pytest.mark.parametrize(
    ("x", "y"), [(0, 0), (1, -1), (-1, 1), (0.5, -0.25), (-1.0, 1.0)]
)
def test_accepts_every_stick_position_in_range(name, x, y):
    assert parse_message(stick(name=name, x=x, y=y)) == StickMessage(
        name, float(x), float(y)
    )


def test_whole_numbers_become_floats():
    """JSON has one number type; the receiver always works in floats."""
    message = parse_message(stick(x=1, y=0))
    assert isinstance(message.x, float) and isinstance(message.y, float)


@pytest.mark.parametrize(
    "raw",
    [
        stick(name="middle"),
        stick(name="Left"),
        stick(name=None),
        stick(x=1.5),
        stick(y=-1.01),
        stick(x=1e9),
        stick(x="0.5"),  # a string that looks like a number
        stick(x=True),  # bool is an int in Python, but not a position
        stick(x=None),
        stick(x=[0.5]),
        stick(extra="field"),
        json.dumps({"type": "stick", "name": "left", "x": 0.0}),  # no y
        json.dumps({"type": "stick", "x": 0.0, "y": 0.0}),  # no name
        # json.loads accepts these non-finite values; a range check written
        # the obvious way lets NaN through, so the parser tests for it.
        '{"type": "stick", "name": "left", "x": NaN, "y": 0.0}',
        '{"type": "stick", "name": "left", "x": Infinity, "y": 0.0}',
        '{"type": "stick", "name": "left", "x": -Infinity, "y": 0.0}',
    ],
)
def test_rejects_invalid_stick_messages(raw):
    with pytest.raises(ProtocolError):
        parse_message(raw)
