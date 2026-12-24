# Phocon

Use your Android phone as a game controller for your Linux PC, over your
local Wi-Fi. The PC gets a genuine virtual gamepad (through the kernel's
`uinput`), so games and emulators see a controller, not a keyboard.

Free and open source (MIT). No accounts, ads, cloud services or internet
connection needed.

**Controls in this release:** D-pad (8-way, with diagonals), A / B / X / Y,
Start / Select, L1 / L2 / R1 / R2, and two analog sticks.

```
Phone (Flutter app) ──WebSocket over Wi-Fi──▶ PC (Python receiver) ──uinput──▶ "Phocon Virtual Gamepad" ──▶ game
```

The companion book, *The Phocon Cookbook* (`book/`), teaches how to build this
exact application by hand, milestone by milestone.

---

## Status

| Verified by the author | How |
|---|---|
| Receiver creates the gamepad; Linux/udev class it as a joystick | `evtest`, `udevadm`, automated tests |
| SDL 3.4 and SDL 2.32 auto-map all 10 buttons and both sticks with correct labels | `tools/sdl_gamepad_check.c`, `tools/sdl2_gamepad_check.py` |
| Android app → receiver → gamepad: all fourteen buttons, both sticks, pairing | Android emulator (Android 17 image) |
| A phone that does not know the pairing code is refused and cannot hold the controller slot | Automated tests against the real receiver process |
| No stuck buttons: app killed, app frozen, app backgrounded, receiver stopped | Android emulator + automated tests |
| Receiver path latency: median 0.32 ms, p95 0.41 ms | `receiver/scripts/measure_latency.py` |

**Not yet verified:** a physical phone over real Wi-Fi, and a real game. See
"Your acceptance test" below. The emulator reaches the receiver over the
host's loopback, so it exercises everything except real Wi-Fi latency and
touch hardware. iOS code exists (Flutter) but has never been built; that
needs a Mac.

---

## Requirements

- **PC:** Linux with the `uinput` kernel module (standard on all major
  distributions), Python 3.11 or newer, a C compiler and kernel headers
  (python-evdev compiles a small extension).
- **Phone:** Android, on the same Wi-Fi network as the PC.
- **To build the app:** Flutter 3.47.6 (via [FVM](https://fvm.app)), the
  Android SDK and JDK 17.

## Install and run the receiver (PC)

```sh
# Arch / EndeavourOS (verified). Debian/Ubuntu: python3-venv python3-dev build-essential
sudo pacman -S --needed git python base-devel linux-api-headers

git clone https://github.com/MythflashX/phocon.git
cd phocon/receiver
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/pip install -e .

# Allow your desktop session to create virtual input devices (once per machine)
sudo install -m 644 udev/60-phocon-uinput.rules /etc/udev/rules.d/
sudo udevadm control --reload && sudo udevadm trigger --name-match=uinput
# If `ls -l /dev/uinput` shows no '+', log out and back in.

.venv/bin/phocon-receiver            # or: .venv/bin/python -m phocon_receiver
```

It prints the address to type on the phone:

```
INFO created virtual gamepad at /dev/input/event17
INFO pairing code: 135 791  (type it into the app once)
INFO listening on ws://0.0.0.0:8765
INFO phone can connect to 192.168.1.42 port 8765 (wlan0)
```

The pairing code is kept in `~/.config/phocon/pairing-code` (readable only by
you) and stays the same across restarts, so the app can reconnect by itself.
Stop the receiver with Ctrl+C: every held button is released and both sticks
are centred.

Options: `--host ADDRESS` (listen on one interface only), `--port N`,
`--verbose` (log every press and stick move), `--new-code` (replace the saved
code), `--code CODE` (use one code for this run only), `--no-pairing` (accept
any phone on the network: unsafe, and only sensible on a network you fully
trust).

## Build and install the app (Android)

```sh
cd phocon/app
fvm install 3.47.6
fvm flutter pub get
fvm flutter run                      # phone connected by USB with USB debugging on
# or build an APK to copy to the phone:
fvm flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

The release APK is signed with Flutter's debug key, which is fine for your own
devices but not for publishing to an app store.

## Use it

1. Start the receiver on the PC.
2. Open Phocon on the phone. On a first run it asks for the address and the
   six-digit pairing code the receiver printed; type them and tap
   **Connect**. The panel closes itself and the lamp at the top turns green.
   The code stays the same across restarts, so it is typed once. To change
   the address later, tap the lamp.
3. Start your game. It sees a controller named **Phocon Virtual Gamepad**.

The app remembers the address and the code. If Wi-Fi drops or the receiver restarts, it
reconnects by itself. Leaving the app releases the controller; returning
reconnects. Only one phone can be connected at a time.

## Verify the gamepad

```sh
cd receiver
.venv/bin/python -m evdev.evtest                  # pick "Phocon Virtual Gamepad", press buttons
gcc ../tools/sdl_gamepad_check.c -o /tmp/sdlcheck $(pkg-config --cflags --libs sdl3) && /tmp/sdlcheck
```

## Run the tests

```sh
cd receiver && .venv/bin/pip install -r requirements-dev.txt && .venv/bin/pytest   # 129 tests
cd app && fvm flutter test                                                         # 58 tests
```

Receiver tests that need `/dev/uinput` are skipped (not passed) where it is
not writable.

## Your acceptance test

These need your hardware; the author could not run them.

1. Phone over Wi-Fi: connect with the PC's Wi-Fi address; hold each button and
   watch `evtest` on the PC.
2. Walk out of Wi-Fi range (or turn Wi-Fi off on the phone) while holding a
   button: the receiver must release it within about 5 seconds.
3. A real game or emulator (for example SuperTuxKart, RetroArch, or any Steam
   game with controller support): it must list *Phocon Virtual Gamepad*, and
   A/B/X/Y, the D-pad, the shoulders and both sticks must match the
   on-screen prompts.
4. Network latency: play for a minute, disconnect, and read the receiver's
   `last network round-trip` log line. Half of it is the network's share.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `cannot create virtual gamepad: … Permission denied` | Install the udev rule (above), then log out and in. |
| `cannot listen on 0.0.0.0:8765: … address already in use` | Another receiver is running: `ss -ltnp \| grep 8765`. |
| App: *No answer from …* | Firewall or different network. Allow TCP 8765 — `sudo ufw allow 8765/tcp`, or on firewalld (Fedora, and Arch with firewalld running) `sudo firewall-cmd --add-port=8765/tcp` and `--permanent --add-port=8765/tcp` to keep it. A phone that pings the PC but cannot open the port is being blocked by the firewall: firewalld's default `public` zone rejects it with "no route to host". Guest Wi-Fi often isolates devices; turn off VPN on the phone. |
| App: *Cannot reach … (Connection refused)* | Receiver not running, or wrong port. |
| App: *Another controller is already connected* | Disconnect the other phone (only one at a time). |
| Game ignores the controller | Start the receiver **before** the game; some games only scan at start-up. |

The book's debugging reference (Part V) covers more cases.

## Security and limitations

- **A pairing code, but no encryption.** A phone must send the six-digit code
  the receiver prints before it can press anything, and the code is compared
  in constant time; but the connection itself is plain WebSocket, so anyone
  who can capture your Wi-Fi traffic can read the code and the button
  presses. The receiver only ever exposes a gamepad (it cannot type text or
  run commands) and validates every message. Use `--host` to limit which
  interface it listens on, and do not run it on networks you do not trust.
- Linux only on the PC side; Android only tested on the phone side.
- L2 and R2 are buttons, not analog triggers: a finger on glass cannot
  report how far it has squeezed. SDL still presents them to games as
  trigger axes, at 0 or full scale.
- No rumble and no motion sensors.
- One controller (one phone) at a time.
- The phone's own touch-to-network delay and real-Wi-Fi latency are not yet
  measured.

## Repository layout

```
receiver/   Python receiver: phocon_receiver/ (server, protocol, gamepad, pairing), tests/, scripts/, udev/
app/        Flutter app: lib/ (main, connection, protocol, retro, widgets/), test/,
            tool/make_icon.py (regenerates the launcher icons)
tools/      SDL 3 (C) and SDL 2 (Python) gamepad checkers
book/       The Phocon Cookbook (Typst sources; build with book/build.py)
```

Each milestone is a git tag (`m1` … `m9`), matching the book's chapters.

## Build the book

```sh
python3 -m venv book/.venv && book/.venv/bin/pip install -r book/requirements.txt
book/.venv/bin/python book/build.py      # writes book/out/phocon-cookbook.pdf
```

## License

MIT, see `LICENSE`. Third-party licenses: `THIRD_PARTY_LICENSES.md`.
