"""Validation tests: every way a message can be wrong must raise ProtocolError."""

import json

import pytest

from phocon_receiver.protocol import (
    MAX_MESSAGE_BYTES,
    ButtonMessage,
    ProtocolError,
    parse_message,
)


def button(**fields) -> str:
    message = {"type": "button", "name": "a", "pressed": True}
    message.update(fields)
    return json.dumps(message)


@pytest.mark.parametrize(
    "name",
    ["a", "b", "x", "y", "up", "down", "left", "right", "start", "select"],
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
        button(name="l1"),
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
