#import "../lib.typ": *

= Creating the Linux Virtual Gamepad <ch-gamepad>

#step[Goal]
Milestone 2: a Python class, `VirtualGamepad`, that creates a device called
*Phocon Virtual Gamepad*, presses and releases its eight buttons, and never
leaves a button stuck when it closes. At the end, Linux and SDL both recognise
the device as a gamepad.

#step[Prerequisites]
- @ch-server completed (tag `m1`).
- You have read @ch-input and @ch-uinput.

#step[Concepts]

=== The button map is the heart of the receiver

Phocon's phone and PC agree on eight short button *names*: `a`, `b`, `x`, `y`,
`up`, `down`, `left`, `right`. The receiver translates each name into a Linux
event code. Keeping this table in one place has two benefits:

- It is the *allow-list*. A name that is not in the table cannot reach the
  kernel.
- Adding a button later means adding one line.

#table(
  columns: (auto, auto, auto, auto),
  table.header([Name], [Linux code], [Number], [SDL sees]),
  [`a`], [`BTN_A` (= `BTN_SOUTH`)], [304], [`a`],
  [`b`], [`BTN_B` (= `BTN_EAST`)], [305], [`b`],
  [`x`], [`BTN_X` (= `BTN_NORTH`)], [307], [`x`],
  [`y`], [`BTN_Y` (= `BTN_WEST`)], [308], [`y`],
  [`up`], [`BTN_DPAD_UP`], [544], [`dpup`],
  [`down`], [`BTN_DPAD_DOWN`], [545], [`dpdown`],
  [`left`], [`BTN_DPAD_LEFT`], [546], [`dpleft`],
  [`right`], [`BTN_DPAD_RIGHT`], [547], [`dpright`],
)

@ch-input explains why `BTN_X` is called "north" by the kernel yet shows up as
X in games.

=== Why remember held buttons?

The kernel does not offer "release everything". If the phone disconnects while
your thumb is on the D-pad, someone must send the release, or the character
keeps walking forever. So `VirtualGamepad` keeps a set of buttons it has
pressed and not yet released, and `release_all()` releases exactly those.

#step[Implementation]

First, install the permission rule so your user can open `/dev/uinput` (see
@ch-uinput for what it does). Create the file:

#src("HEAD", "receiver/udev/60-phocon-uinput.rules")

Install it and apply it without rebooting:

```sh
# run from the repository root
sudo install -m 644 receiver/udev/60-phocon-uinput.rules /etc/udev/rules.d/
sudo udevadm control --reload
sudo udevadm trigger --name-match=uinput
ls -l /dev/uinput        # a '+' after the permissions shows the ACL is active
```

#note[The author's machine already had an identical rule from the
`steam-devices` package, so this step was confirmed equivalent but not run from
scratch. If `ls -l` shows no `+`, log out and back in: `uaccess` permissions are
applied per login session.]

Now the gamepad module:

#src("m2", "receiver/phocon_receiver/gamepad.py")

A small script for watching it work by eye:

#src("m2", "receiver/scripts/press_demo.py")

And the automated tests:

#src("m2", "receiver/tests/test_gamepad.py")

#step[Code walkthrough]

/ Lines 10–19, `BUTTON_CODES`: The allow-list described above. `ecodes` is
  python-evdev's copy of the constants in `linux/input-event-codes.h`, so
  `ecodes.BTN_A` is the number 304.
/ Lines 22–23, `GamepadUnavailable`: Our own exception type. The receiver will
  catch it and print a helpful message, instead of leaking a raw `OSError`.
/ Line 30: The capabilities dictionary: "this device produces `EV_KEY` events,
  and only these eight codes". `UInput` adds `EV_SYN` automatically.
/ Lines 32–39: Creating `UInput` performs the whole sequence from @ch-uinput:
  open `/dev/uinput`, declare capabilities, set name and IDs, create. The device
  exists as soon as this returns. `BUS_VIRTUAL` honestly reports that no
  physical bus is involved; vendor and product 0 mean "not a known controller".
/ Lines 40–44: Opening `/dev/uinput` without permission raises `OSError`
  (`PermissionError` is a subclass); python-evdev raises `UInputError` for
  other setup failures. Both become `GamepadUnavailable`. The `from exc`
  keeps the original error attached for debugging.
/ Lines 47–49, `device_path`: python-evdev opens the new `/dev/input/eventN`
  for us; we expose its path so tools and tests can find the device.
/ Lines 51–59, `set_button`: Writes one `EV_KEY` event (value `1` or `0`) and
  immediately `syn()`, which sends `SYN_REPORT` and completes the frame.
  `BUTTON_CODES[name]` raises `KeyError` for unknown names. Validation in a
  @ch-validation makes sure that never happens with network input.
/ Lines 61–66, `release_all`: Releases every held button in one frame. Sorting
  makes the event order predictable, which keeps logs and tests stable.
/ Lines 68–76: `close()` releases before destroying the device. `__enter__`
  and `__exit__` make the class a context manager, so a `with` block guarantees
  cleanup even if the code inside raises an exception.
/ Test, lines 16–18: `skipif` skips the whole file on machines without uinput
  access, such as most CI servers. A skipped test proves nothing, and pytest
  reports it as skipped rather than passed.
/ Test, lines 21–29, `read_key_events`: Reads back from the real
  `/dev/input/eventN` using `select` with a short timeout, so a bug produces a
  failed assertion instead of a test that hangs.

#step[Execution]

Terminal 1, start the event monitor that ships with python-evdev. It lists the
devices you can read and asks you to choose one:

```sh
cd receiver && source .venv/bin/activate
python -m evdev.evtest
```

Terminal 2, run the demo. It creates the gamepad and waits 3 seconds:

```sh
cd receiver && source .venv/bin/activate
python scripts/press_demo.py
```

As soon as the demo prints `created /dev/input/eventN`, start (or restart)
terminal 1's `evtest` and select the *Phocon Virtual Gamepad* entry.

#step[Expected result]

The demo prints:

```output
created /dev/input/event17; waiting 3 s so you can attach a viewer
press a
press b
…
press right
device closed
```

And `evtest` shows one press frame and one release frame per button
(abbreviated):

```output
time 1793181307.593077 type 1 (EV_KEY), code 304  (('BTN_A', 'BTN_GAMEPAD', 'BTN_SOUTH')), value 1
time 1793181307.593077 ------------- SYN_REPORT -------------
time 1793181307.893243 type 1 (EV_KEY), code 304  (('BTN_A', 'BTN_GAMEPAD', 'BTN_SOUTH')), value 0
time 1793181307.893243 ------------- SYN_REPORT -------------
time 1793181308.093471 type 1 (EV_KEY), code 305  (('BTN_B', 'BTN_EAST')), value 1
…
time 1793181309.59544  type 1 (EV_KEY), code 544  (BTN_DPAD_UP), value 1
```

Your event number and timestamps will differ.

#step[Verification]

*1. The automated tests:*

```sh
pytest -v
```

```output
tests/test_gamepad.py::test_device_exposes_all_buttons PASSED
tests/test_gamepad.py::test_press_and_release_reach_the_kernel PASSED
tests/test_gamepad.py::test_release_all_releases_only_held_buttons PASSED
tests/test_server.py::test_server_acknowledges_message PASSED
```

What they prove: the kernel accepted our device with exactly eight buttons, and
presses, releases and `release_all()` arrive on the real event device in the
right order. What they do not prove: that a _game_ treats the device as a
gamepad. The next two checks cover that.

*2. What the kernel and udev think.* While the demo is running:

```sh
grep -A8 'Phocon' /proc/bus/input/devices
udevadm info --query=property /dev/input/event17 | grep ID_INPUT
```

```output
N: Name="Phocon Virtual Gamepad"
P: Phys=py-evdev-uinput
S: Sysfs=/devices/virtual/input/input32
U: Uniq=
H: Handlers=event17 js0
B: PROP=0
B: EV=200003
B: KEY=f00000000 0 0 0 1b000000000000 0 0 0 0

ID_INPUT=1
ID_INPUT_JOYSTICK=1
```

`ID_INPUT_JOYSTICK=1` is the property games look for. The `js0` handler is the
legacy joystick interface, which very old games use; the kernel created it
automatically because the device looks like a joystick.

*3. What SDL thinks.* SDL is what most games use, so this is the closest you
can get to a game without starting one. The repository includes a small SDL 3
program:

#src("HEAD", "tools/sdl_gamepad_check.c")

```sh
# from the repository root, with the venv active
# Arch: sudo pacman -S --needed sdl3     (provides the library and headers)
gcc tools/sdl_gamepad_check.c -o sdl_gamepad_check $(pkg-config --cflags --libs sdl3)
./sdl_gamepad_check &                  # watches for 30 seconds
python receiver/scripts/press_demo.py
```

```output
GAMEPAD ADDED: Phocon Virtual Gamepad
mapping: 0600ce4850686f636f6e205669727400,Phocon Virtual Gamepad,a:b0,b:b1,x:b2,y:b3,
         dpup:b4,dpdown:b5,dpleft:b6,dpright:b7,platform:Linux,
a down
a up
b down
…
dpright up
GAMEPAD REMOVED
```

SDL built the mapping on its own: every one of our button names lines up with
the SDL button of the same meaning. (The mapping line is wrapped here to fit
the page.)

#step[Troubleshooting]

/ `GamepadUnavailable: cannot create virtual gamepad: [Errno 13] Permission denied`:
  Your user cannot write `/dev/uinput`. Install the udev rule above, then log
  out and back in. Check with `ls -l /dev/uinput` and `getfacl /dev/uinput`.
/ `[Errno 2] No such file or directory: '/dev/uinput'`: The module is not
  loaded and no static node exists. Run `sudo modprobe uinput`; to load it at
  every boot, `echo uinput | sudo tee /etc/modules-load.d/uinput.conf`.
/ `evtest` does not list the Phocon device: `evtest` lists devices only at
  start-up, so start it _after_ the demo has created the device. If it is still
  missing, you lack read access to `/dev/input/eventN`. Joystick devices
  normally get a `uaccess` ACL automatically; check with `getfacl`.
/ `python -m evdev.evtest -c` crashes with `SystemError … ioctl_EVIOCGREP`:
  This is a bug in python-evdev 2.0.0 when printing capabilities of devices
  without keyboard auto-repeat. Use `/proc/bus/input/devices` instead, as shown
  above.
/ The tests are reported as `SKIPPED`: `/dev/uinput` is not writable for the
  user running pytest. Fix the permissions; skipped tests verify nothing.
/ SDL prints nothing: SDL only detects devices that appear while it runs, so
  start `sdl_gamepad_check` first, then the demo.

#step[Checkpoint]
- ☐ `ls -l /dev/uinput` shows you have access (a `+` ACL or your group).
- ☐ The demo's presses and releases appear in `evtest`.
- ☐ `udevadm` reports `ID_INPUT_JOYSTICK=1`.
- ☐ All four tests pass, and none are skipped.
- ☐ Commit: `git add -A && git commit -m "Milestone 2"`. Your files now match
      tag `m2`.
