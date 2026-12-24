"""Milestone 14: the pairing link, and the QR code that carries it.

Typing an address, a port and six digits on a phone keyboard is the slowest
part of starting a game, and the part a visiting friend gets wrong. The
receiver prints its own details as a QR code; the app's camera reads them.

The link is one URL:

    phocon://192.168.1.42:8765?code=636512

A private scheme, not http, because nothing should ever try to fetch it: it
is a set of connection details, meaningful only to the Phocon app. The code
is omitted when the receiver runs with --no-pairing, and the app then leaves
its code box empty, which is what that receiver expects.
"""

import io
from urllib.parse import urlencode

import segno

SCHEME = "phocon"


def pairing_url(host: str, port: int, code: str | None) -> str:
    """The link a phone needs in order to connect, as text."""
    query = f"?{urlencode({'code': code})}" if code else ""
    return f"{SCHEME}://{host}:{port}{query}"


def qr_lines(text: str) -> list[str]:
    """The QR code for `text`, as lines of block characters for a terminal.

    Two rows of the code share one character cell (upper and lower half
    blocks), so the square comes out square in a terminal font rather than
    twice as tall as it is wide.
    """
    # terminal() writes to a stream rather than returning the drawing.
    buffer = io.StringIO()
    segno.make(text, error="m").terminal(out=buffer, compact=True)
    return buffer.getvalue().rstrip("\n").split("\n")
