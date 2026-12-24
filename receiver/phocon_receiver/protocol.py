"""The Phocon wire protocol: parse and validate messages from the phone.

Every message is one WebSocket text frame containing a JSON object. The phone
introduces itself first, and only then may it press anything:

    {"type": "hello", "protocol": 2, "code": "123456"}
    {"type": "button", "name": "a", "pressed": true}
    {"type": "stick", "name": "left", "x": -0.5, "y": 0.25}

Anything else is rejected with ProtocolError before it can reach the gamepad.
The receiver answers an accepted hello with a welcome, and sends errors when
needed.
"""

import json
import math
from dataclasses import dataclass

from phocon_receiver.gamepad import BUTTON_CODES, STICK_AXES

# Version 2 (milestone 9) added the hello handshake, so a version 1 app
# cannot talk to this receiver, and both sides say so rather than hanging.
PROTOCOL_VERSION = 2

# Real messages are under 60 bytes; this limit is checked again by the server.
MAX_MESSAGE_BYTES = 256

# A pairing code is six digits. The limit only bounds what a stranger can
# make the receiver compare; the comparison itself rejects anything wrong.
MAX_CODE_LENGTH = 32


class ProtocolError(ValueError):
    """The message is malformed or not allowed. The text is safe to send back."""


@dataclass(frozen=True)
class HelloMessage:
    """The phone's first message: which protocol it speaks, and its code."""

    protocol: int
    code: str


@dataclass(frozen=True)
class ButtonMessage:
    name: str
    pressed: bool


@dataclass(frozen=True)
class StickMessage:
    """One stick position. x and y are -1.0 … 1.0; positive is right and down."""

    name: str
    x: float
    y: float


Message = HelloMessage | ButtonMessage | StickMessage


def parse_message(raw: str | bytes) -> Message:
    """Turn one raw WebSocket message into a validated message object."""
    if isinstance(raw, bytes):
        raise ProtocolError("binary messages are not supported")
    if len(raw.encode()) > MAX_MESSAGE_BYTES:
        raise ProtocolError("message too large")
    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        raise ProtocolError("message is not valid JSON") from None
    if not isinstance(data, dict):
        raise ProtocolError("message must be a JSON object")

    match data.get("type"):
        case "hello":
            return _parse_hello(data)
        case "button":
            return _parse_button(data)
        case "stick":
            return _parse_stick(data)
        case _:
            raise ProtocolError("unknown message type")


def _parse_hello(data: dict) -> HelloMessage:
    if set(data) != {"type", "protocol", "code"}:
        raise ProtocolError("hello message needs exactly: type, protocol, code")
    protocol = data["protocol"]
    code = data["code"]
    if isinstance(protocol, bool) or not isinstance(protocol, int):
        raise ProtocolError("protocol must be a whole number")
    if not isinstance(code, str):
        raise ProtocolError("code must be a string")
    if len(code) > MAX_CODE_LENGTH:
        raise ProtocolError("code is too long")
    return HelloMessage(protocol=protocol, code=code)


def _parse_button(data: dict) -> ButtonMessage:
    if set(data) != {"type", "name", "pressed"}:
        raise ProtocolError("button message needs exactly: type, name, pressed")

    name = data["name"]
    pressed = data["pressed"]
    if not isinstance(name, str) or name not in BUTTON_CODES:
        raise ProtocolError("unknown button name")
    # bool is checked explicitly: in Python, 1 and 0 are ints, not bools.
    if not isinstance(pressed, bool):
        raise ProtocolError("pressed must be true or false")
    return ButtonMessage(name=name, pressed=pressed)


def _parse_stick(data: dict) -> StickMessage:
    if set(data) != {"type", "name", "x", "y"}:
        raise ProtocolError("stick message needs exactly: type, name, x, y")
    name = data["name"]
    if not isinstance(name, str) or name not in STICK_AXES:
        raise ProtocolError("unknown stick name")
    return StickMessage(name=name, x=_axis(data["x"], "x"), y=_axis(data["y"], "y"))


def _axis(value: object, label: str) -> float:
    """Validate one stick coordinate: a real number from -1 to 1."""
    # bool first: in Python, True is also an int.
    if isinstance(value, bool) or not isinstance(value, int | float):
        raise ProtocolError(f"{label} must be a number")
    # NaN and infinity pass a range check written the obvious way; they would
    # reach the kernel as a nonsense axis position.
    if not math.isfinite(value):
        raise ProtocolError(f"{label} must be a finite number")
    if not -1.0 <= value <= 1.0:
        raise ProtocolError(f"{label} must be between -1 and 1")
    return float(value)


def welcome_message(device: str, player: int) -> str:
    """First message to every accepted phone: proves this is a Phocon receiver.

    `player` is which gamepad the phone was given, counting from 1. It is an
    added field rather than a new protocol version: an older app ignores what
    it does not know, and 2 still means the same handshake.
    """
    return json.dumps(
        {
            "type": "welcome",
            "protocol": PROTOCOL_VERSION,
            "device": device,
            "player": player,
        }
    )


def error_message(text: str) -> str:
    return json.dumps({"type": "error", "message": text})
