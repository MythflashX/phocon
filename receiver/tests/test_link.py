"""Milestone 14 tests: the pairing link and its QR code."""

from urllib.parse import parse_qs, urlparse

import pytest

from phocon_receiver.link import SCHEME, pairing_url, qr_lines


def test_the_link_carries_address_port_and_code():
    url = pairing_url("192.168.1.42", 8765, "636512")
    assert url == "phocon://192.168.1.42:8765?code=636512"
    parts = urlparse(url)
    assert (parts.scheme, parts.hostname, parts.port) == (SCHEME, "192.168.1.42", 8765)
    assert parse_qs(parts.query)["code"] == ["636512"]


def test_a_receiver_without_pairing_offers_no_code():
    """--no-pairing: the app must leave its code box empty, not guess one."""
    assert pairing_url("10.0.0.5", 9000, None) == "phocon://10.0.0.5:9000"


@pytest.mark.parametrize("code", ["", None])
def test_an_empty_code_is_the_same_as_none(code):
    assert "?" not in pairing_url("10.0.0.5", 9000, code)


def test_the_qr_code_is_square_and_quiet_bordered():
    lines = qr_lines(pairing_url("192.168.1.42", 8765, "636512"))
    # Two code rows per text row, so the drawing is about half as tall as wide.
    assert 0 < len(lines) < len(lines[0])
    assert len({len(line) for line in lines}) == 1  # no ragged edges
    # A scanner needs the quiet zone: the outer ring is all background.
    assert set(lines[0]) == {"█"}


def test_the_qr_code_is_readable_back(capsys):
    """Decode the drawing: the squares really do say what the link says.

    Rebuilt from the half-block characters rather than trusting the encoder.
    The drawing is inverted, as terminals are: a drawn block is a light
    module, and a blank is a dark one. So "█" is two light rows, " " two
    dark, "▀" light above dark, and "▄" dark above light.
    """
    url = pairing_url("192.168.1.42", 8765, "636512")
    rows = []
    for line in qr_lines(url):
        top, bottom = [], []
        for char in line:
            top.append(char in " ▄")
            bottom.append(char in " ▀")
        rows.append(top)
        rows.append(bottom)
    # The same modules segno says the code has, including the quiet zone.
    import segno

    expected = [list(row) for row in segno.make(url, error="m").matrix_iter(border=4)]
    decoded = [[1 if cell else 0 for cell in row] for row in rows[: len(expected)]]
    assert decoded == [[int(bool(cell)) for cell in row] for row in expected]
