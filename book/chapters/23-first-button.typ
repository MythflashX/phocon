#import "../lib.typ": *

= The First Button: Press and Release <ch-first-button>

#step[Goal]
Milestone 3, the first end-to-end milestone. The app shows a connection bar and
one large *A* button. Holding *A* on the phone holds `BTN_A` on the Linux
virtual gamepad; lifting the finger releases it. Killing the app mid-press
still releases it.

#step[Prerequisites]
- @ch-receiver completed: the receiver runs and passes its tests.
- @ch-ws-client completed.

#step[Concepts]

=== Widgets and state

A Flutter screen is a tree of *widgets*, immutable descriptions of the UI.
A `StatefulWidget` pairs with a `State` object that survives rebuilds and holds
changing data. When state changes, `setState` asks Flutter to rebuild that
part of the tree.

=== Raw pointers, not taps

As @ch-touch-flow explains, a game button must report the moment of touch and
the moment of release. `Listener` delivers raw pointer events:

#table(
  columns: (auto, 1fr),
  table.header([Event], [When]),
  [`PointerDownEvent`], [A finger touches the widget.],
  [`PointerUpEvent`], [That finger lifts.],
  [`PointerCancelEvent`], [The system takes the touch away, for example for a navigation gesture or an incoming call. The finger may still be on the glass, but we will never hear from it again.],
)

Every pointer has an id. Tracking ids, not just "pressed or not", handles two
fingers on one button correctly.

#step[Implementation]

The button widget:

#src("m3", "app/lib/widgets/game_button.dart")

Replace `lib/main.dart` with the controller screen:

#src("m3", "app/lib/main.dart")

The widget tests:

#src("m3", "app/test/game_button_test.dart")

Remove the template's placeholder test if your Flutter version created one
(`test/widget_test.dart`); it tests the old "Hello World" screen.

#step[Code walkthrough]

/ `game_button.dart`, lines 16–17: The whole contract of the widget:
  `onChanged(true)` once when the first finger lands, `onChanged(false)` once
  when the last finger leaves.
/ Lines 28–30: The set of pointer ids on the button. `_pressed` is derived
  from it, so the two can never disagree.
/ Lines 32–36, `_down`: Reports a press only on the transition from "no
  fingers" to "one finger".
/ Lines 41–45, `_up`: Handles both up and cancel. `remove` returns `false` for
  a pointer we never saw, so stray events are ignored.
/ Lines 47–52, `dispose`: If the button disappears while held, for example
  when the screen is rebuilt or closed, it reports a release on its way out.
/ Lines 56–61: `Listener` instead of `GestureDetector`, as explained above.
/ Lines 62–88: Visual feedback: the button shrinks to 92 %, lightens and
  loses its shadow while pressed.
/ `main.dart`, lines 16–25: A dark Material 3 theme seeded with Phocon's
  green.
/ Lines 37–39: The screen owns one `PhoconConnection` and two text
  controllers, and disposes all three in lines 41–47.
/ Lines 49–56: The Connect button toggles. An unparsable port falls back to
  8765.
/ Lines 62–64: `ListenableBuilder` rebuilds the column whenever the connection
  calls `notifyListeners()`.
/ Lines 75–80: The *A* button. Its `onChanged` goes straight to
  `sendButton('a', pressed)`.
/ Lines 108–113: A Dart 3 `switch` _expression_ returns a record
  `(label, color)` for each state. The compiler checks that every enum value is
  handled.
/ Lines 123–156: Address and port fields are disabled while connected, so the
  address cannot change under a live connection.
/ Test, "two fingers": Uses two pointer ids to verify there is no release
  until the last finger lifts.
/ Test, "removing a held button": Replaces the whole widget tree while a finger
  is down and expects a release from `dispose`.

#step[Execution]

*On the emulator.* The emulator reaches the PC through the special address
`10.0.2.2`.

```sh
# terminal 1, receiver/ with the venv active
python -m phocon_receiver
# terminal 2, receiver/ with the venv active: choose "Phocon Virtual Gamepad"
python -m evdev.evtest
# terminal 3, app/
fvm flutter run
```

In the app, enter `10.0.2.2`, tap *Connect*, then press and hold *A*.

*On your phone over Wi-Fi.* Find the PC's Wi-Fi address with
`ip -brief -4 address`, for example `192.168.1.42`. Make sure the phone is on
the same Wi-Fi network, then run `fvm flutter run` with the phone connected by
USB. Once the app is installed you can unplug it. Enter the PC's address and
connect.

#step[Expected result]

The status turns green and reads *Connected*. While you hold *A*, `evtest`
shows `BTN_A` value `1`; when you lift your finger, value `0`.

#step[Verification]

*1. Automated tests:*

```sh
fvm flutter test           # 00:00 +6: All tests passed!
```

*2. Scripted end-to-end test on the emulator.* `adb` can hold a finger on the
screen for an exact time: a "swipe" that starts and ends at the same point. On
a 1080 × 2340 emulator screen, the *A* button's centre is at about
(540, 1342). Use `adb exec-out screencap -p > screen.png` to find it on yours.

```sh
adb shell input swipe 540 1342 540 1342 1500     # hold A for 1.5 s
```

The author watched the gamepad with a small logging script instead of `evtest`;
its output, slightly simplified:

```output
1793182027.117 BTN_A DOWN
1793182028.606 BTN_A UP          <- 1.49 s later
```

*3. The stuck-button test.* Hold *A* for 5 seconds, and after 1.5 seconds
kill the app as abruptly as Android allows:

```sh
adb shell input swipe 540 1342 540 1342 5000 &
sleep 1.5; adb shell am force-stop io.github.mythflashx.phocon
```

The author's run:

```output
1793182040.260 BTN_A DOWN
force-stop at 1793182041.742
1793182041.996 BTN_A UP          <- released by the receiver 0.25 s after the kill
INFO client disconnected: ('127.0.0.1', 56154) (all buttons released)
```

The app never sent a release, but the button was released anyway. That is the
`finally` block from @ch-receiver at work.

*What these tests prove:* touch input on a real Android system reaches the Linux
gamepad with correct press and release timing, and an app crash cannot leave
the button stuck. *What they do not prove:* behaviour over real Wi-Fi, which
needs your phone. The emulator talks to the PC through a virtual network
inside the same machine.

#step[Troubleshooting]

/ *Cannot reach 192.168.… (Connection refused)*: The receiver is not running,
  or it is listening on a different port.
/ *No answer from …*: Packets are being dropped. Check the PC's firewall
  (@ch-network), that both devices are on the same network, and that the
  network has no client isolation.
/ *Cannot reach 10.0.2.2* on a real phone: `10.0.2.2` only works inside the
  emulator. Use the PC's Wi-Fi address.
/ The button does not react, but the status is green: Check the receiver's
  log. A `rejected message` warning means the app and receiver disagree about
  the protocol.
/ Pressing works only after a delay: Make sure you used `Listener`, not
  `GestureDetector(onTap: …)`.

#step[Checkpoint]
- ☐ Holding *A* on the device holds `BTN_A` on the PC; releasing releases it.
- ☐ Force-stopping the app while holding *A* releases `BTN_A` within a second.
- ☐ All 6 Flutter tests and all 46 receiver tests pass.
- ☐ Commit and compare with tag `m3`.

#note[*Verified by the author:* everything above on the Android emulator
(Pixel 5 image). *Not yet verified:* a physical phone over Wi-Fi. If your
results differ, the Troubleshooting section and @ch-network are the places to
start.]
