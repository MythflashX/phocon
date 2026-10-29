#import "../lib.typ": *

= Known Limitations and Future Improvements <ch-limits>

== Known limitations

/ Controls: D-pad and A/B/X/Y only. No analog sticks, triggers, shoulder
  buttons, Start, Select or guide button.
/ Platforms: the receiver runs on Linux only. The app is tested on Android
  only; the iOS project exists but has never been built (that needs a Mac with
  Xcode). macOS as a host would need a different virtual-device mechanism.
/ One player: one phone at a time, one virtual gamepad.
/ Security: no pairing, authentication or encryption (@ch-security).
/ Discovery: the PC's address is typed by hand; there is no automatic search.
/ Verification: physical phones, real Wi-Fi and real games were not tested by
  the author (@ch-acceptance).
/ Latency: the phone's own touch-to-send delay is not measured.
/ Haptics: one light tick per press; no rumble from games (force feedback is
  not forwarded).
/ Release signing: the release APK is signed with Flutter's debug key; fine
  for personal use, not for an app store.
/ Tooling: `python -m evdev.evtest -c` crashes on this device with python-evdev
  2.0.0 (a library bug with devices that lack keyboard auto-repeat).

== Sensible next steps

Each builds on the existing design without changing its foundations.

+ *Pairing code.* The receiver prints a short random code at start-up; the app
  sends it in a `hello` message before any button. That stops other devices on
  the network from using an idle receiver. The code must not be logged after it
  is printed, and the protocol version should become 2.
+ *Start and Select.* The worked plan in @ch-structure; a one-hour change.
+ *Analog sticks.* `EV_ABS` axes (`ABS_X`, `ABS_Y`) with a range and
  resolution declared at creation, a joystick widget with a dead zone, and a
  message such as `{"type": "axis", "name": "lx", "value": 0.42}` validated
  to the range −1 to 1. Neutral (0) must be restored on disconnect, just like
  buttons.
+ *Automatic discovery.* The receiver advertises itself with mDNS/DNS-SD, and
  the app lists receivers on the network instead of asking for an address.
+ *A systemd user service* so the receiver starts with your desktop session.
  The SIGTERM handling from @ch-reliability already makes it stop cleanly.
