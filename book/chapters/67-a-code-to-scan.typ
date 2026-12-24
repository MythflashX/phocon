#import "../lib.typ": *

= A code to scan <ch-scan>

#step[Goal]

Replace typing an address, a port and six digits with pointing the phone's
camera at the terminal.

#step[Prerequisites]

Milestone 9 for the pairing code, and @ch-two-players for the reason this
matters more than it used to: the person doing the typing is now a guest
who has never seen the app.

#step[Concepts]

*The slowest part of starting a game.* Everything else in Phocon takes
seconds. Reading `192.168.1.42`, `8770` and `636512` off a monitor across
the room and typing them into three boxes on a phone keyboard takes a
minute and goes wrong about a third of the time — a transposed digit gives
"wrong pairing code", a wrong last octet gives a timeout, and neither
error says which of the three fields is at fault.

*One link, not three fields.* The receiver prints a single URL:

```output
phocon://192.168.1.42:8770?code=636512
```

`phocon:` rather than `http:` on purpose. Nothing should ever try to fetch
this; it is a set of connection details meaningful only to one app, and
giving it an http scheme invites a browser, a link preview or a scanner
app to make a request to a port that is not an HTTP server. A private
scheme makes the mistake impossible rather than merely unlikely.

A receiver running `--no-pairing` prints the link with no query string, and
the app then leaves its code box empty — which is exactly what that
receiver expects to receive.

*A QR code is a picture, so it does not go through the logger.* Every other
line the receiver prints is a timestamped log record. Nineteen rows of
block characters each prefixed with `2026-12-24 14:39:18,267 INFO` is not a
scannable square. `show_invitation` logs the address as a record and prints
the drawing straight to stdout.

*Half-blocks, and an inverted drawing.* A terminal cell is about twice as
tall as it is wide, so a QR drawn one cell per module comes out as a tall
rectangle that some scanners refuse. `segno`'s compact terminal output puts
two module rows in one cell using `▀` and `▄`, which makes the square
square. It also draws *light* modules as blocks and dark ones as blanks,
suiting a light-on-dark terminal — worth knowing before writing a test that
decodes the drawing back.

*Scanning fills the form; it does not replace it.* The scan writes into the
same three fields and leaves them visible. If the camera picks up a QR code
from an old session — a screenshot, another machine — the user can see
what was filled in and fix it. A scanner that connected invisibly would
turn a stale code into an unexplained failure.

*What a camera is pointed at is not trusted input.* `parsePairingLink` runs
the scanned string through the same `validateAddress` and `validateCode`
the typed fields get, and returns null for anything else. A camera sees
whatever is in front of it: Wi-Fi codes, parcel labels, a business card.

#step[Implementation]

The link, and the drawing:

#src("m13", "receiver/phocon_receiver/link.py", lines: (25, 41))

Printing it — the address as a log record, the square as plain output:

#src("m13", "receiver/phocon_receiver/server.py", lines: (210, 226))

Reading it back, on the phone:

#src("m13", "app/lib/pairing_link.dart", lines: (46, 62))

And what the screen does with a frame the decoder liked:

#src("m13", "app/lib/widgets/scan_screen.dart", lines: (45, 62))

#step[Code walkthrough]

/ `link.py`, lines 25–28: `urlencode` rather than string concatenation, and
  a falsy code — `None` or `""` — produces no query string at all.

/ `link.py`, lines 38–41: `terminal()` writes to a stream and returns
  nothing, which is the kind of API detail that costs ten minutes and one
  `AttributeError` to discover.

/ `server.py`, lines 219–222: A QR code is a convenience. If drawing it
  fails for any reason the address has still been logged, and the receiver
  carries on; a missing picture must never be the thing that stops a
  gamepad from working.

/ `pairing_link.dart`, lines 53–61: Scheme first, then the same two
  validators the form uses, then the code. Every rejection is a plain
  `null`: there is no half-applied result, so the fields can never end up
  holding an address from the QR and a code from last week.

/ `scan_screen.dart`, lines 46–55: `_done` guards the pop. The camera keeps
  delivering frames after a successful read, and popping a route twice
  removes the screen underneath it.

/ `scan_screen.dart`, lines 58–61: A code that was read but is not ours
  gets said out loud. Silence would look identical to a camera that is not
  working.

#step[Execution]

```bash
cd receiver && .venv/bin/pip install -r requirements.txt && .venv/bin/pytest -q
.venv/bin/phocon-receiver -v
cd ../app && fvm flutter test && fvm flutter build apk --release
```

#step[Expected result]

The receiver prints a square under the usual lines; tapping *SCAN* in the
app opens the camera, and the three fields fill themselves.

```output
INFO phone can connect to 192.168.1.42 port 8770

  Scan this in the Phocon app  (phocon://192.168.1.42:8770?code=636512)

  █████████████████████████████████████
  ████ ▄▄▄▄▄ ██▀▀ █▀ ▀█▀▀▄▀█ ▄▄▄▄▄ ████
  ████ █   █ █ ▄▀▀█▀█  ▀ ▄▀█ █   █ ████
  ████ █▄▄▄█ █ ▀▀█ ▄▄▀█ ▀▄██ █▄▄▄█ ████
  …
```

#step[Verification]

*1. The square really says the link.*
`test_the_qr_code_is_readable_back` rebuilds the module grid from the
half-block characters — remembering that the drawing is inverted — and
compares it to the matrix `segno` reports for the same text. It checks the
drawing, not just the encoder.

*2. The quiet zone survives.* `test_the_qr_code_is_square_and_quiet_bordered`
asserts the outer rows are all background and no line is ragged. A QR code
with its margin trimmed is one many scanners will not read, and it is an
easy thing to break while tidying up output.

*3. Rubbish is refused.* The Dart tests feed `parsePairingLink` an https
URL, a Wi-Fi QR code, plain text, an empty string, a port of 99999 and a
code with letters, and require null from every one.

*4. On a device.* On the Android emulator the SCAN button opens the
screen, Android asks for the camera, and the preview appears behind the
reticle with the hint under it. The emulator's camera is a rendered room,
so what has *not* been exercised there is reading a real square off a real
monitor; that needs a phone.

#step[Troubleshooting]

/ The square is a tall rectangle, or will not scan: the output is not the
  compact form, or something has reflowed it. Both halves of each cell
  matter.

/ *That is not a Phocon code*: the camera is reading some other QR in
  frame. Fill the reticle with the receiver's square.

/ The preview is black: Android refused the camera. Settings → Apps →
  Phocon → Permissions, or type the three fields.

/ The app connects to the wrong machine after scanning: the QR was from
  another session still on screen somewhere. The fields show what was
  read — that is why they stay visible.

#step[Checkpoint]

A guest joins by pointing a camera at a terminal. Tag: `m13`.
