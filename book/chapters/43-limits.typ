#import "../lib.typ": *

= Known Limitations and Future Improvements <ch-limits>

#note[This chapter lists the limitations of v0.1.0, the version built in
Parts I–IV. Part VI resolves the first three "next steps" below: Start and
Select (@ch-start-select), analog sticks (@ch-sticks) and a pairing code
(@ch-pairing). Everything else here still stands.]

== Known limitations

/ Controls: D-pad and A/B/X/Y only. No analog sticks, triggers, shoulder
  buttons, Start, Select or guide button. (Sticks and the two menu keys
  arrive in Part VI; triggers, shoulders and the guide button do not.)
/ Platforms: the receiver runs on Linux only. The app is tested on Android
  only; the iOS project exists but has never been built (that needs a Mac with
  Xcode). macOS as a host would need a different virtual-device mechanism.
/ One player: one phone at a time, one virtual gamepad.
/ Security: no pairing, authentication or encryption (@ch-security). A
  pairing code arrives in @ch-pairing; encryption does not.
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

+ *Pairing code.* #emph[Done in @ch-pairing.] The receiver prints a short
  random code at start-up; the app sends it in a `hello` message before any
  button. The protocol version became 2, and the code turned out to be worth
  saving rather than regenerating, because the app reconnects by itself.
+ *Start and Select.* #emph[Done in @ch-start-select.]
+ *Analog sticks.* #emph[Done in @ch-sticks], with one change of plan: both
  axes travel in one message, `{"type": "stick", "name": "left", "x": -0.5,
  "y": 0.25}`, so a diagonal cannot be split across two packets and seen as a
  position the thumb was never in.
+ *Automatic discovery.* The receiver advertises itself with mDNS/DNS-SD, and
  the app lists receivers on the network instead of asking for an address.
+ *A systemd user service* so the receiver starts with your desktop session.
  The SIGTERM handling from @ch-reliability already makes it stop cleanly.
+ *Triggers and shoulder buttons.* `BTN_TL`/`BTN_TR` are two more entries in
  `BUTTON_CODES`; analog triggers are `ABS_Z`/`ABS_RZ`, which the stick work
  in @ch-sticks has already paved the way for (a trigger is half an axis:
  0 to 32767).
+ *Encryption.* The one thing a pairing code does not give you. A self-signed
  certificate and `wss://` would protect the code and the presses from anyone
  capturing Wi-Fi traffic, at the cost of teaching the phone to trust that
  certificate.
