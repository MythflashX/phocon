# Third-party licenses

Phocon itself is MIT-licensed (see `LICENSE`). It depends on the following
software. Versions are the ones pinned in this repository; licenses were read
from each package's published metadata.

## Receiver (Python, runs on the PC)

| Package | Version | License | Role |
|---|---|---|---|
| [websockets](https://github.com/python-websockets/websockets) | 17.2 | BSD-3-Clause | WebSocket server |
| [evdev](https://github.com/gvalkov/python-evdev) (python-evdev) | 2.0.0 | BSD-3-Clause | Linux input / uinput bindings |

Development only (not needed to run the receiver):

| Package | Version | License | Role |
|---|---|---|---|
| [pytest](https://github.com/pytest-dev/pytest) | 8.4.2 | MIT | Test runner |
| [ruff](https://github.com/astral-sh/ruff) | 0.16.10 | MIT | Formatter and linter |

## App (Flutter, runs on the phone)

| Package | Version | License | Role |
|---|---|---|---|
| [Flutter SDK](https://github.com/flutter/flutter) (incl. Dart) | 3.47.6 | BSD-3-Clause | UI toolkit and language |
| [shared_preferences](https://pub.dev/packages/shared_preferences) | ^2.5.6 | BSD-3-Clause | Remembers the last PC address |
| [flutter_lints](https://pub.dev/packages/flutter_lints) (dev) | ^6.0.0 | BSD-3-Clause | Lint rules |

`app/pubspec.lock` lists every transitive Dart package; all come from the
Flutter and Dart teams' repositories under BSD-3-Clause.

## Book build tools (not part of the application)

| Package | Version | License | Role |
|---|---|---|---|
| [typst](https://github.com/messense/typst-py) (Python binding of Typst) | 0.15.0 | Apache-2.0 | PDF typesetting |
| [pypdf](https://github.com/py-pdf/pypdf) | 6.1.1 | BSD-3-Clause | PDF validation |

The PDF embeds fonts bundled with Typst: Libertinus Serif (SIL Open Font
License 1.1) and DejaVu Sans Mono (Bitstream Vera / DejaVu license).

## Optional diagnostic tools (`tools/`)

| Software | License | Note |
|---|---|---|
| [SDL 3](https://github.com/libsdl-org/SDL) | zlib | Used by `sdl_gamepad_check.c`; install from your distribution |
| [pygame-ce](https://github.com/pygame-community/pygame-ce) | LGPL-2.1 | Used by `sdl2_gamepad_check.py`; install separately, not distributed |
