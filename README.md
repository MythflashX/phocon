# Phocon

Use your Android phone as a game controller for your Linux PC, over your
local Wi-Fi. The PC gets a genuine virtual gamepad (through the kernel's
`uinput`), so games and emulators see a controller, not a keyboard.

Free and open source (MIT). No accounts, ads, cloud services or internet
connection needed.

**Controls in this release:** D-pad (8-way, with diagonals), A / B / X / Y,
Start / Select, L1 / L2 / R1 / R2, and two analog sticks.

```
Phone (Flutter app) ──WebSocket over Wi-Fi──▶ PC (Python receiver) ──uinput──▶ "Phocon Virtual Gamepad 1…N" ──▶ game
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
| A physical phone over real Wi-Fi: buttons and sticks reached the gamepad, 48.7 ms round-trip | Xiaomi 2201123G → a second Linux machine on the same Wi-Fi |
| A phone that does not know the pairing code is refused and cannot hold a controller slot | Automated tests against the real receiver process |
| Two phones at once: two devices in `/dev/input`, two controllers in SDL, neither one's buttons on the other's pad | Android emulator + a second client, `tools/sdl2_gamepad_check.py`, automated tests |
| Scanner: camera opens, previews and decodes; the link it reads fills the three fields | Android emulator (preview and permissions), automated tests of the link format and of the drawn QR decoded back to its modules |
| The layout editor: controls drag, pinch, clamp at the edge, survive a restart, and stay inert while being moved | Android emulator + automated tests |
| Several named layouts: made, switched, renamed, deleted; each keeps its own arrangement, and the one in use survives a reinstall | Android emulator + automated tests |
| No stuck buttons: app killed, app frozen, app backgrounded, receiver stopped | Android emulator + automated tests |
| Receiver path latency: median 0.32 ms, p95 0.41 ms | `receiver/scripts/measure_latency.py` |

**Not yet verified:** a real game played to the end, and scanning a QR code
with a physical phone's camera (the emulator has no real camera, so only the
preview was exercised there). See "Your acceptance test" below. iOS code
exists (Flutter) but has never been built; that needs a Mac. See "iOS"
below for what is and is not in place.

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
INFO created virtual gamepad at /dev/input/event17 (Phocon Virtual Gamepad 1)
INFO up to 4 players; each phone that connects gets its own gamepad
INFO pairing code: 135 791  (type it into the app once)
INFO listening on ws://0.0.0.0:8770
INFO phone can connect to 192.168.1.42 port 8770

  Scan this in the Phocon app  (phocon://192.168.1.42:8770?code=135791)

  █████████████████████████████████████
  ████ ▄▄▄▄▄ ██▀▀ █▀ ▀█▀▀▄▀█ ▄▄▄▄▄ ████
  ████ █   █ █ ▄▀▀█▀█  ▀ ▄▀█ █   █ ████
                  … 19 rows …
  █████████████████████████████████████
```

Tap **SCAN** in the app and point the phone at that square: the address,
port and code fill themselves in. Typing them by hand still works.

The pairing code is kept in `~/.config/phocon/pairing-code` (readable only by
you) and stays the same across restarts, so the app can reconnect by itself.
Stop the receiver with Ctrl+C: every held button is released and both sticks
are centred.

Options: `--host ADDRESS` (listen on one interface only), `--port N`,
`--players N` (how many phones may play at once, 1-8, default 4),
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

That APK carries native code for all three Android architectures, so it runs
on any phone. Two ways to make a smaller one, and one trap:

- `--split-per-abi` writes one APK per architecture, around 20-25 MB each
  instead of 67 MB. Install `app-arm64-v8a-release.apk` on any phone from
  the last decade. Their version codes are offset by architecture, so
  installing the universal APK over one of these is refused as a downgrade:
  uninstall first.
- `--target-platform android-x64` builds for the emulator only — and
  **overwrites `app-release.apk` with a build that no phone can run**. It
  crashes at launch with `Could not find 'libflutter.so'`. Rebuild without
  the flag before installing on a phone.

The release APK is signed with Flutter's debug key, which is fine for your own
devices but not for publishing to an app store.

## Use it

1. Start the receiver on the PC.
2. Open Phocon on the phone. On a first run it asks for the address, port and
   the six-digit pairing code. Tap **SCAN** and point the camera at the QR
   code in the terminal, or type the three fields and tap **Connect**. The
   panel closes itself and the lamp at the top turns green, with a red badge
   saying which player you are.
3. Start your game. It sees a controller named **Phocon Virtual Gamepad 1**.

The app remembers the address and the code. If Wi-Fi drops or the receiver restarts, it
reconnects by itself. Leaving the app releases the controller; returning
reconnects.

### Saving several layouts

A fighting game and a kart racer want different pads. Open the panel and
use the **LAYOUT** picker:

- the name of the layout in use, tap to switch between saved ones
- **NEW LAYOUT…** copies the arrangement on screen under a new name and
  opens the editor on it
- **RENAME…** and **DELETE** act on the one in use; the last layout cannot
  be deleted, because the pad has to be drawn as something

Switching is instant and is remembered, so the pad comes back on the
layout it was left on. Each layout holds its own positions and sizes;
editing one never touches the others.

Upgrading from an older version keeps the single layout you had: it
becomes the first profile, named *Default*.

### Rearranging the pad

Nobody's thumbs are the same length. Tap the lamp, then **ARRANGE**: every
control gets an outline and a name, and you can

- **drag** any of them anywhere on the screen, and
- **pinch** to make it bigger or smaller, between half and double size.

**DONE** goes back to playing, **RESET** restores the layout it shipped with.
What you arrange is saved on the phone and used from then on, including the
sizes. While you are editing, the controls are inert: a drag across the
D-pad moves the D-pad rather than walking your character into a wall.

Positions are stored as fractions of the screen rather than pixels, so the
same layout means the same thing if you later use a bigger phone. The
printed PHOCON wordmark disappears once you have moved anything — a control
parked on top of lettering looks like a bug.

### Playing together

Every phone that connects gets its own gamepad: **Phocon Virtual Gamepad 1**,
**2**, and so on, each a separate device in `/dev/input` and a separate
controller in the game. The pairing code is the machine's, not the player's,
so a friend scans the same QR code. The receiver allows four players unless
`--players` says otherwise, and turns away the phone after the last slot
with *all N controller slots are in use*.

Pads are created when they are first needed, so a game started before anyone
connects does not see three idle controllers, and kept afterwards, so a
player who drops off Wi-Fi and comes back is still player 2 to the game.

## iOS

The app is Flutter, so an iOS build is plausible, but **it has never been
compiled or run** — nobody here has a Mac. What is in place:

- the Xcode project, targeting iOS 15 (the scanner plugin needs 12+)
- landscape orientations declared
- `NSLocalNetworkUsageDescription`, without which iOS 14+ silently refuses
  the connection to a receiver on your own Wi-Fi
- `NSCameraUsageDescription`, without which iOS kills the app the moment
  the scanner opens

What is still needed, all of it on a Mac: `fvm flutter build ios`, a
signing identity, and a run on a real device. Expect the usual first-build
Xcode arguments. Cleartext `ws://` is fine — App Transport Security covers
`NSURLSession`, and Dart's sockets do not go through it.

Sideloading onto your own phone works with a free Apple ID but the build
expires after seven days; a paid developer account ($99/year) makes it a
year and is the only way to put it on a friend's phone.

## Verify the gamepad

```sh
cd receiver
.venv/bin/python -m evdev.evtest                  # pick "Phocon Virtual Gamepad 1", press buttons
gcc ../tools/sdl_gamepad_check.c -o /tmp/sdlcheck $(pkg-config --cflags --libs sdl3) && /tmp/sdlcheck
```

## Run the tests

```sh
cd receiver && .venv/bin/pip install -r requirements-dev.txt && .venv/bin/pytest   # 159 tests
cd app && fvm flutter test                                                         # 123 tests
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
   game with controller support): it must list *Phocon Virtual Gamepad 1*, and
   A/B/X/Y, the D-pad, the shoulders and both sticks must match the
   on-screen prompts.
4. Network latency: play for a minute, disconnect, and read the receiver's
   `last network round-trip` log line. Half of it is the network's share.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `cannot create virtual gamepad: … Permission denied` | Install the udev rule (above), then log out and in. |
| `cannot listen on 0.0.0.0:8770: … address already in use` | Another receiver is running: `ss -ltnp \| grep 8770`. |
| App: *No answer from …* | Firewall or different network. Allow TCP 8770 — `sudo ufw allow 8770/tcp`, or on firewalld (Fedora, and Arch with firewalld running) `sudo firewall-cmd --add-port=8770/tcp` and `--permanent --add-port=8770/tcp` to keep it. A phone that pings the PC but cannot open the port is being blocked by the firewall: firewalld's default `public` zone rejects it with "no route to host". Guest Wi-Fi often isolates devices; turn off VPN on the phone. |
| App: *Cannot reach … (Connection refused)* | Receiver not running, or wrong port. |
| App: *The PC is full: all N controller slots are in use* | Someone is on every pad. Disconnect a phone, or restart the receiver with a higher `--players`. |
| The app crashes the moment it opens | The APK does not match the phone's CPU. `adb logcat -b crash -d \| grep libflutter` confirms it. Rebuild with `fvm flutter build apk --release` (no `--target-platform`) and reinstall. |
| A layout will not move a control | It is as wide as the space it sits in. Pinch it smaller first, then drag. |
| App: *That is not a Phocon code* while scanning | The camera is reading some other QR code. Point it at the square the receiver printed. |
| Scanning does nothing and the camera is black | Phocon was refused the camera. Allow it in Android Settings → Apps → Phocon → Permissions, or type the three fields instead. |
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
- The layout is per-phone and lives on that phone; there is no way to copy
  one to a friend's. Controls can be moved and resized but not hidden or
  added, so a pad you never use stays on screen, out of the way.
- Up to eight players, and four unless asked otherwise. Every player is a
  full pad; there is no way to split one pad between two phones.
- The QR code carries the pairing code in the clear, as a sticky note on a
  monitor would. Anyone who can photograph your screen can join the game.
- The phone's own touch-to-network delay and real-Wi-Fi latency are not yet
  measured.

## Repository layout

```
receiver/   Python receiver: phocon_receiver/ (server, protocol, gamepad, pairing, link), tests/, scripts/, udev/
app/        Flutter app: lib/ (main, connection, protocol, pairing_link, layout, retro, widgets/), test/,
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
