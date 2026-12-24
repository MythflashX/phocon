#import "../lib.typ": *

= Debugging Reference <ch-debugging>

When something does not work, find the last step that still works. Work along
the path of a press (@ch-touch-flow), from the phone to the game, and stop
at the first check that fails.

== Step-by-step localisation

#table(
  columns: (auto, 1fr, 1fr),
  table.header([\#], [Check], [If it fails]),
  [1], [Receiver log shows `created virtual gamepad`], [uinput problem: @ch-receiver-testing.],
  [2], [Receiver log shows `phone can connect to <address>`], [Use `ip -brief -4 address`; check you picked the Wi-Fi address.],
  [3], [Phone browser on `http://<address>:8770/` → receiver logs `connection rejected (426 …)`], [Network problem: firewall, guest Wi-Fi isolation, VPN, different network.],
  [4], [App shows *Connected*; log shows `client connected`], [Read the app's message line; see the table below.],
  [5], [`phocon-receiver --verbose` logs `a down` / `a up` on presses], [App-side problem: check the widget's `onChanged` reaches `sendButton`.],
  [6], [`evtest` shows `BTN_A` 1 and 0], [`gamepad.py` or permissions: rerun `pytest tests/test_gamepad.py`.],
  [7], [`tools/sdl_gamepad_check.c` shows `a down` / `a up`], [SDL does not see a gamepad: check `ID_INPUT_JOYSTICK=1` with `udevadm`.],
  [8], [The game reacts], [Start the receiver _before_ the game; check the game's controller settings; try Steam Input.],
)

== App messages

#table(
  columns: (1fr, 1fr),
  table.header([Message], [Meaning and fix]),
  [Enter the PC address shown by the receiver.], [The address field is empty.],
  [Enter only the address, e.g. 192.168.1.42 …], [You typed `ws://`, a port, or a space. Type the bare address.],
  [Port must be between 1 and 65535.], [Fix the port; the receiver's default is 8770.],
  [Cannot reach A:P (Connection refused).], [The PC answered, but nothing listens on that port: receiver not running, or wrong port.],
  [Cannot reach A:P (No route to host / Network is unreachable).], [Wrong address, or the phone is not on the PC's network.],
  [No answer from A:P. Is the receiver running?], [Packets are dropped: firewall or Wi-Fi client isolation. A phone that answers `ping` but cannot open the port is being refused by the PC's firewall; with firewalld, `sudo firewall-cmd --add-port=8770/tcp` opens it for this session.],
  [A:P did not identify as a Phocon receiver.], [Something other than the receiver listens there, or the receiver is too old (no welcome).],
  [Receiver speaks protocol N, this app speaks M.], [Update the app or the receiver so both are the same release.],
  [Another controller is already connected to this PC.], [Disconnect the other phone or client; the slot frees within 5 s of it disappearing.],
  [Connection lost. Retrying in N s…], [Normal after Wi-Fi hiccups or a receiver restart; it reconnects by itself.],
  [Paused in background.], [The app was hidden; it reconnects when shown.],
  [Receiver rejected a message: …], [App and receiver disagree on the protocol: a bug. Check both `protocol` files.],
)

== Useful commands

```sh
ss -ltnp | grep 8770                       # who listens on the port
ip -brief -4 address                       # this PC's addresses
grep -A8 Phocon /proc/bus/input/devices    # the device as the kernel sees it
udevadm info --query=property /dev/input/eventN | grep ID_INPUT
getfacl /dev/uinput                        # who may create devices
python -m evdev.evtest                     # watch events live
phocon-receiver --verbose                  # log every press
adb logcat -s flutter                      # the app's own errors (Android)
```

== Debugging techniques used while building Phocon

/ Turn on the library's debug log: `websockets` logs every frame at DEBUG.
  That is how the hidden 10-second close timeout was found (@ch-reliability).
/ Write the failing test first: the ping-timeout test failed before the bug
  was understood, and kept the fix honest afterwards.
/ Read crash output on the device: `adb logcat -s flutter` showed the
  unhandled `Invalid port` error that left the app stuck.
/ Read the source of the layer below: SDL's automatic mapping rules were read
  from `SDL_sysjoystick.c` rather than guessed.
