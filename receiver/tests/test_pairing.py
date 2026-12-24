"""Milestone 9 tests: making, storing and reading the pairing code.

Every test writes inside pytest's tmp_path, never the user's own config.
"""

import stat
from pathlib import Path

import pytest

from phocon_receiver.pairing import (
    CODE_DIGITS,
    config_path,
    grouped,
    is_wellformed,
    load_or_create,
    new_code,
    save,
)


def test_a_new_code_is_six_digits():
    for _ in range(50):
        code = new_code()
        assert len(code) == CODE_DIGITS
        assert code.isdigit()


def test_codes_are_not_all_the_same():
    """A weak generator, or a forgotten seed, would show up here."""
    assert len({new_code() for _ in range(50)}) > 25


def test_leading_zeros_are_kept():
    """000042 must stay six characters: the phone types what it reads."""
    assert all(len(f"{n:06d}") == CODE_DIGITS for n in (0, 42, 999999))
    assert is_wellformed("000042")


@pytest.mark.parametrize(
    "code", ["", "12345", "1234567", "12345a", "123 456", "abcdef"]
)
def test_malformed_codes_are_recognised(code):
    assert not is_wellformed(code)


def test_the_code_survives_a_restart(tmp_path):
    """The app reconnects by itself, so the code must not change under it."""
    path = tmp_path / "phocon" / "pairing-code"
    first = load_or_create(path)
    assert load_or_create(path) == first
    assert path.read_text().strip() == first


def test_new_code_replaces_the_saved_one(tmp_path):
    path = tmp_path / "pairing-code"
    first = load_or_create(path)
    second = load_or_create(path, renew=True)
    assert second != first
    assert load_or_create(path) == second


def test_the_file_is_readable_only_by_its_owner(tmp_path):
    path = tmp_path / "pairing-code"
    load_or_create(path)
    assert stat.S_IMODE(path.stat().st_mode) == 0o600


def test_a_world_readable_file_is_tightened(tmp_path):
    path = tmp_path / "pairing-code"
    path.write_text("111111\n")
    path.chmod(0o644)
    save("222222", path)
    assert stat.S_IMODE(path.stat().st_mode) == 0o600


def test_a_damaged_file_is_replaced_rather_than_trusted(tmp_path):
    path = tmp_path / "pairing-code"
    path.write_text("not a code\n")
    code = load_or_create(path)
    assert is_wellformed(code)
    assert path.read_text().strip() == code


def test_surrounding_whitespace_is_ignored(tmp_path):
    """A code edited by hand usually ends up with a stray newline or space."""
    path = tmp_path / "pairing-code"
    path.write_text("  314159  \n")
    assert load_or_create(path) == "314159"


def test_config_path_follows_the_xdg_variable(monkeypatch, tmp_path):
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path))
    assert config_path() == tmp_path / "phocon" / "pairing-code"


def test_config_path_falls_back_to_dot_config(monkeypatch):
    monkeypatch.delenv("XDG_CONFIG_HOME", raising=False)
    monkeypatch.setenv("HOME", "/home/someone")
    assert config_path() == Path("/home/someone/.config/phocon/pairing-code")


def test_grouped_splits_the_code_in_half():
    assert grouped("123456") == "123 456"
