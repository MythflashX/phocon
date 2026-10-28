"""The Phocon wire protocol: parse and validate messages from the phone.

Every message is one WebSocket text frame containing a JSON object:

    {"type": "button", "name": "a", "pressed": true}

Anything else is rejected with ProtocolError before it can reach the gamepad.
"""

import json
from dataclasses import dataclass

from phocon_receiver.gamepad import BUTTON_CODES

PROTOCOL_VERSION = 1

# Real messages are under 60 bytes; this limit is checked again by the server.
MAX_MESSAGE_BYTES = 256


class ProtocolError(ValueError):
    """The message is malformed or not allowed. The text is safe to send back."""


@dataclass(frozen=True)
class ButtonMessage:
    name: str
    pressed: bool


def parse_message(raw: str | bytes) -> ButtonMessage:
    """Turn one raw WebSocket message into a validated ButtonMessage."""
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

    if data.get("type") != "button":
        raise ProtocolError("unknown message type")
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
