#import "../lib.typ": *

= The Full Controller: D-pad and Face Buttons <ch-full-controller>

#step[Goal]
Milestone 4: a landscape, full-screen controller with an 8-way D-pad on the
left and A, B, X, Y in the Xbox diamond on the right. A thumb can roll across
the D-pad from one direction to the next, including diagonals, without lifting.

#step[Prerequisites]
- @ch-first-button completed (tag `m3`): one button works end to end.

#step[Concepts]

=== Why the D-pad is one widget

Flutter sends all events of one finger to the widget it first touched. If the
D-pad were four separate `GameButton`s, a thumb that landed on *up* and slid to
*right* would keep reporting to *up*, and *right* would never be pressed. A
real D-pad is a single rocking plate, so ours is a single widget that looks at
_where_ each finger is and decides which directions that position presses.

=== Turning a position into directions

#diagram(
  flow(
    node[touch position\ (x, y)],
    node[offset from\ centre],
    node[angle with\ `atan2`],
    node[one of\ 8 sectors],
    node[1 or 2\ directions],
  ),
  caption: [From touch position to pressed directions.],
)

The circle around the D-pad's centre is cut into eight 45° slices. Four slices
point straight up, down, left and right; the four between them are diagonals
and press two directions at once. A small *dead zone* in the middle presses
nothing, so a thumb resting in the centre does not jitter between directions.

`atan2(dy, dx)` returns the angle of a vector in radians, from −π to π. On a
screen, y grows _downwards_, so positive angles go clockwise from "right":
90° is *down*. Adding 22.5° before dividing by 45 centres each slice on its
direction:

#table(
  columns: (auto, auto, auto),
  table.header([Angle (degrees)], [Sector], [Pressed]),
  [−22.5 … 22.5], [0], [right],
  [22.5 … 67.5], [1], [down + right],
  [67.5 … 112.5], [2], [down],
  [112.5 … 157.5], [3], [down + left],
  [157.5 … 202.5], [4], [left],
  [202.5 … 247.5], [5], [up + left],
  [247.5 … 292.5], [6], [up],
  [292.5 … 337.5], [7], [up + right],
)

=== Reporting only changes

The D-pad remembers which directions it pressed last time. After every finger
movement it computes the new set and reports the *difference*: releases first,
then presses. Rolling from *up* through the diagonal to *right* therefore sends
exactly: up ↓, right ↓, up ↑ — never a burst of redundant messages.

=== Landscape and immersive mode

A controller is held sideways. `SystemChrome.setPreferredOrientations` locks the
app to landscape, and `android:screenOrientation="sensorLandscape"` in the
manifest makes Android start it that way, without a portrait flash.
*Immersive sticky* mode hides the status and navigation bars; a swipe from the
edge shows them briefly. The first time, Android itself explains this with a
"Viewing full screen" notice.

#step[Implementation]

The D-pad:

#src("m4", "app/lib/widgets/dpad.dart")

The face buttons reuse `GameButton` from @ch-first-button:

#src("m4", "app/lib/widgets/face_buttons.dart")

In `main.dart`, `main()` now sets up landscape and full screen before the app
starts:

#src("m4", "app/lib/main.dart", lines: (1, 20))

and the single *A* button is replaced by the two clusters, sized to the screen:

#src("m4", "app/lib/main.dart", lines: (89, 108))

Add the orientation to the `<activity>` element of the Android manifest:

#src("m4", "app/android/app/src/main/AndroidManifest.xml", lines: (8, 13))

New tests:

#src("m4", "app/test/dpad_test.dart")
#src("m4", "app/test/controller_screen_test.dart")

#step[Code walkthrough]

/ `dpad.dart`, line 15, `directionsAt`: A pure function: same input, same
  output, no state. That is what makes the geometry easy to unit-test.
/ Lines 16–19: The offset from the centre, and the dead-zone check: within a
  quarter of the radius nothing is pressed.
/ Lines 22–23: The angle in degrees, shifted by 22.5° and wrapped into
  0–360 with `% 360`, then integer-divided (`~/`) by 45 into a sector 0–7.
/ Lines 24–33: A `const` list of sets indexed by sector, in clockwise order
  from *right*.
/ Lines 48–49: `_byPointer` remembers the directions each finger presses;
  `_pressed` is their union as last reported.
/ Lines 51–62, `_update`: Computes the new union with `fold`, reports releases
  (`_pressed.difference(now)`) before presses, then stores the new state.
/ Lines 64–72: Down and move both call `_track`; up and cancel both call
  `_untrack`. Treating cancel as up is, again, what prevents stuck buttons.
/ Lines 74–80: As in `GameButton`, a D-pad that disappears releases what it
  held.
/ Lines 97–141, `_DPadPainter`: Draws the cross with a `CustomPainter`: three
  equal "arms" per side, the pressed arms lit, and a small triangle on each.
  `shouldRepaint` compares set identity, which works because `_update` always
  creates a new set.
/ `face_buttons.dart`, lines 18–26: A small local function builds one aligned
  `GameButton`. The `Stack` with four `Align`s places them in a diamond inside
  a square.
/ Lines 32–35: Y top, X left, B right, A bottom: the Xbox layout from
  @ch-input, which matches the Linux codes SDL expects.
/ `main.dart`, lines 11–19: `main` is now `async`, because the two
  `SystemChrome` calls talk to the platform. `ensureInitialized()` must run
  before any platform call.
/ Lines 93–96: Both clusters get the same square: 90 % of the available height,
  but never more than 40 % of the width, so they fit on narrow and wide phones.
/ `main.dart`, `_send` (not shown above): a light haptic tick on every press,
  then `sendButton`. Haptics need no Android permission.
/ Test "sector borders sit at 22.5 degrees": 25.5/70 is about 20° from the
  axis (still *right*); 32.6/70 is about 25° (already *up + right*).
/ Test "rolling the thumb": Drags one pointer from *up*, through the diagonal,
  to *right*, and checks the exact event sequence.
/ `controller_screen_test.dart`: Sets a 2340 × 1080 phone-sized test view
  and checks every control is present with no layout overflow.

#step[Execution]

```sh
fvm flutter test
fvm flutter run
```

#step[Expected result]

The app opens in landscape, full screen. The first time, Android shows its
"Viewing full screen" notice; tap *Got it*.

#figure(
  image("../images/controller.png", width: 100%),
  caption: [The milestone 4 controller on a Pixel 5 emulator (shown with the
  milestone 5 connection bar).],
)

#step[Verification]

*1. Tests:* `fvm flutter test` reports `+15: All tests passed!` at this
milestone: the 6 earlier tests plus 8 D-pad tests and 1 screen test.

*2. Every button reaches the gamepad.* With the receiver and `evtest` running,
press each control once. The author scripted this on the emulator with
`adb shell input swipe X Y X Y 300` for each control and recorded:

```output
BTN_A DOWN / UP          (A)
BTN_B DOWN / UP          (B)
BTN_NORTH DOWN / UP      (X: BTN_X and BTN_NORTH are the same code, 307)
BTN_WEST DOWN / UP       (Y: BTN_Y and BTN_WEST are the same code, 308)
BTN_DPAD_UP, _DOWN, _LEFT, _RIGHT DOWN / UP
```

*3. The roll.* A swipe from the *up* arm to the *right* arm passes through the
diagonal:

```sh
adb shell input swipe 640 339 918 617 1200
```

```output
BTN_DPAD_UP DOWN
BTN_DPAD_RIGHT DOWN
BTN_DPAD_UP UP
BTN_DPAD_RIGHT UP
```

*4. What a game sees.* `tools/sdl_gamepad_check.c` (@ch-gamepad) printed
`x down`, `y down`, `b down` for X, Y and B pressed in the app: SDL labels
match the phone's labels.

#step[Troubleshooting]

/ The app opens in portrait: Check `android:screenOrientation` in the
  manifest, and that `main()` awaits `setPreferredOrientations`.
/ A `RenderFlex overflowed` stripe: The screen is smaller than expected.
  `LayoutBuilder` sizing should prevent this; check that both clusters receive
  the computed `size`.
/ Diagonals are hard to hit: Increase the diagonal sectors' share, or lower
  `deadZone`. Change `directionsAt` and its tests together.
/ Two buttons pressed at once only register one: Make sure each face button is
  its own `GameButton` (its own `Listener`); Flutter delivers each finger to
  the widget under it.

#step[Checkpoint]
- ☐ All 15 Flutter tests pass.
- ☐ Every control produces the right Linux code in `evtest`.
- ☐ Rolling across the D-pad presses the diagonal on the way.
- ☐ Your files match tag `m4`.
