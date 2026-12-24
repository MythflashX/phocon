"""Milestone 9: the pairing code that decides which phone may connect.

Until now any device on the network could press the buttons. A short code,
shown by the receiver and typed once into the app, fixes that without
certificates, accounts or a server anywhere.

The code is kept in the user's config directory rather than made afresh on
every start, because the app reconnects by itself: a new code at every
restart would break every reconnection and have to be retyped.
"""

import os
import secrets
from pathlib import Path

CODE_DIGITS = 6

# Long enough that a stolen code is not worth brute-forcing by hand, short
# enough to read off a screen and type on a phone.
CODE_RANGE = 10**CODE_DIGITS


def config_path() -> Path:
    """Where the code lives: $XDG_CONFIG_HOME/phocon/pairing-code."""
    base = os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"
    return Path(base) / "phocon" / "pairing-code"


def new_code() -> str:
    """A fresh code from the system's cryptographic random source.

    `secrets`, not `random`: the `random` module is a predictable generator
    meant for simulations, and its output can be reconstructed from earlier
    values.
    """
    return f"{secrets.randbelow(CODE_RANGE):0{CODE_DIGITS}d}"


def is_wellformed(code: str) -> bool:
    return len(code) == CODE_DIGITS and code.isdigit()


def save(code: str, path: Path) -> None:
    """Write the code so that only its owner can read it."""
    path.parent.mkdir(parents=True, exist_ok=True)
    # O_CREAT with mode 0600 keeps the secret private from the moment the
    # file exists; writing first and fixing permissions afterwards would
    # leave a window where anyone could read it.
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(descriptor, "w") as handle:
        handle.write(code + "\n")
    os.chmod(path, 0o600)  # the file may have existed with wider permissions


def load_or_create(path: Path | None = None, *, renew: bool = False) -> str:
    """The saved pairing code, making and saving one if needed."""
    path = path or config_path()
    if not renew:
        try:
            saved = path.read_text().strip()
        except OSError:  # missing file, unreadable directory
            saved = ""
        if is_wellformed(saved):
            return saved
    code = new_code()
    save(code, path)
    return code


def grouped(code: str) -> str:
    """ "123456" -> "123 456", which is easier to read off a screen."""
    half = len(code) // 2
    return f"{code[:half]} {code[half:]}"
