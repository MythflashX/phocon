#import "../lib.typ": *

= A pad you can rearrange <ch-rearranging>

#step[Goal]

Let the player drag the controls where their thumbs actually are, resize
them, and have it remembered.

#step[Prerequisites]

@ch-shell, which is where the seven positions being replaced came from.

#step[Concepts]

*Hardcoded was always borrowed ergonomics.* The layout from milestone 10
was arrived at honestly — a real phone, a real pair of hands, a lot of
nudging — and that is exactly the problem. It fits one pair of hands. A
player with shorter thumbs, a bigger phone, or a game that only needs a
D-pad has no way to say so. The positions were right; being the only
positions was not.

*Fractions, not pixels.* A placement is an `Alignment` pair, -1 to 1, and
a size is a multiplier on the cluster unit the whole pad is already drawn
from. Saving pixels would tie an arrangement to the screen it was made on;
saving fractions means the same saved layout is the same arrangement on a
5-inch phone and on a tablet. It also means the clamp is trivial: nothing
can be dragged off-screen, because -1 and 1 *are* the edges.

*Alignment is a fraction of the room left over.* This is the one piece of
arithmetic in the milestone. `Align` does not place a child's centre at a
fraction of the box; it spends `box - child` of travel over the two units
from -1 to 1. So a drag of `dx` pixels is `2·dx / (box.width -
child.width)` of alignment, and a control exactly as wide as its box
cannot move horizontally at all — which is why the conversion is guarded
rather than assumed.

*One gesture, two meanings.* `onScaleUpdate` carries both a focal-point
delta and a scale factor, so a single handler gives dragging with one
finger and resizing with two, with no mode to switch between. The scale
arrives as a multiple of where the gesture began, so the size at the start
of the pinch has to be remembered for its duration.

*The control underneath must not feel the gesture.* A drag that starts on
the D-pad's up arrow is a drag, not a press. The child is wrapped in
`IgnorePointer` while editing: the editor owns every touch, and nothing
reaches the control. Forgetting this does not look like a bug while you
test it with a mouse — it looks like a character walking into a wall while
you rearrange your pad.

*Damaged settings should cost you one control, not all seven.* `decode`
reads each control separately and falls back to that control's default
when its entry is missing or malformed, rather than throwing the whole
layout away. A file written by a future version that renames something
then costs the player one position, not their arrangement.

#step[Implementation]

What can be placed, and how big it is before the player has an opinion:

#src("m14", "app/lib/layout.dart", lines: (16, 33))

Moving and resizing, both clamped at the point of change rather than
wherever they are later read:

#src("m14", "app/lib/layout.dart", lines: (54, 58))

The defaults — the same seven numbers milestone 10 arrived at by hand:

#src("m14", "app/lib/layout.dart", lines: (106, 114))

The pixels-to-alignment conversion:

#src("m14", "app/lib/widgets/layout_editor.dart", lines: (49, 69))

And how a control is built and placed, in edit mode or out of it:

#src("m14", "app/lib/main.dart", lines: (273, 291))

#step[Code walkthrough]

/ `layout.dart`, lines 16–33: An enum with data on it: each control carries
  the label the editor shows and the fraction of the cluster unit it is
  drawn at. Adding a control later means one entry here and one `place`
  call, not a new coordinate system.

/ `layout.dart`, lines 54–58: `movedBy` clamps, `scaledTo` clamps. Doing it
  here means no other code has to remember to, and a hand-edited settings
  file gets the same treatment as a thumb.

/ `layout_editor.dart`, lines 50–62: `context.size` is the control as
  actually laid out, which is the only honest source for its width — the
  shoulders are a column and the menu keys are a row, so neither is the
  square `size` suggests. `room` can be zero or negative for a control
  wider than its box, hence the guard.

/ `layout_editor.dart`, lines 63–66: Scale is only applied when it is not
  exactly 1, so a one-finger drag never nudges the size through
  floating-point noise.

/ `main.dart`, lines 276–291: `place` takes a builder rather than a widget,
  because the size depends on the placement and the placement is looked up
  here. In edit mode the built control goes inside `EditableControl`; out
  of it, straight into the `Align`.

#step[Execution]

```bash
cd app && fvm flutter test && fvm flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

#step[Expected result]

Tapping *LAYOUT* on the connection panel outlines every control and names
it, with the bar across the top.

#figure(
  image("../images/edit-mode.png", width: 100%),
  caption: [Edit mode: each control outlined and labelled, the bar along
  the top where the D-pad and right stick are not, and RESET greyed out
  because nothing has been moved yet.],
)

#step[Verification]

*1. A drag moves the thing, and the move is saved.*
`dragging a control moves it and saves where it went` drags the D-pad up
and to the right on a real widget tree, checks it is drawn further right
and higher than before, and then reads the layout back out of
`SharedPreferences` to confirm the same thing was stored.

*2. Nothing can be lost off the edge.*
`a control dragged hard at the wall stops at the edge` throws a 4000-pixel
drag at the menu keys and expects exactly `ControlPlacement(1, 1)`.

*3. The control underneath never sees the gesture.* The wrapper is given a
child that counts taps and pans; after a tap and a drag the child's count
is zero and the editor's is not.

*4. A damaged file does not brick the pad.* `{`, `null`, `[]`, `"hello"`
and `{"dpad":3}` all decode to the shipped layout, and a file with one
unreadable control keeps the six that are fine.

*5. On a device.* On the Android emulator: open the editor, drag the D-pad
to the middle of the screen, watch RESET come alive, press DONE,
force-stop the app, relaunch — and the D-pad is in the middle, where it
was left.

#step[Troubleshooting]

/ A control will not move: it is as wide as the space it is in. Make it
  smaller first — pinch inwards — and then drag it.

/ The pad is a mess and the player cannot remember what it was: RESET, on
  the editor bar, puts all seven back.

/ The PHOCON lettering disappeared: it is dropped as soon as anything is
  moved, because a control parked on top of it reads as a bug rather than
  a choice.

/ A layout made on a phone looks loose on a tablet: positions are
  fractions, so the arrangement is preserved but the gaps grow with the
  screen. Resize the controls on the device you play on.

#step[Checkpoint]

A controller whose controls are where its owner put them, saved between
runs. Tag: `m14`.
