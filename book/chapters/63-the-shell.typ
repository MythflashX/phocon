#import "../lib.typ": *

= The Shell <ch-shell>

#step[Goal]

Make the app look and sit like a controller. Three things change, and none
of them touches a byte on the wire: where the clusters go, what the screen
is made of, and where the connection fields live when nobody is connecting.

#step[Prerequisites]

Milestones 7 to 9, so there are ten buttons and two sticks to arrange. No
receiver change at all: this chapter never opens `receiver/`.

#step[Concepts]

*A controller is not symmetric.* Up to @ch-sticks the screen was a tidy
grid: D-pad at one edge, face buttons at the other, sticks underneath. A
physical pad does something else. The left thumb rests high, on a stick;
the right thumb rests high, on the face buttons; and the D-pad and the
second stick sit lower and further in, where a thumb reaches by curling
rather than stretching. Staggering the four clusters that way is not
decoration — it is the difference between a thumb that rests and a thumb
that hovers.

*Dead space is a layout tool.* Every cluster is sized from one number, a
fraction of the shorter edge, and then placed by two fractions of the free
space around it. Nothing is positioned in pixels, so the same five lines
hold on a 640-point phone and on a tablet, and the gaps grow with the
screen instead of the controls colliding.

*A control strip is not worth a third of the screen.* The connection bar
was on screen always and useful twice: once to type an address, once when
something broke. It cost roughly a third of the height of a short landscape
phone, and that height came straight out of the thumbs' reach. Replacing it
with a pill that opens a panel buys the whole screen back, as long as the
panel appears by itself at exactly the two moments it is wanted: a first
run with no address saved, and a connection that failed with a reason worth
reading.

*One palette, one object.* Widgets drawn with their own colours look like
widgets. The colours here live in a single class — shell, moulded parts,
caps, printed ink — and every painter draws from it, which is what makes
the screen read as one piece of plastic with parts set into it rather than
as a page with controls on it. Light from above is assumed throughout:
raised things carry a shadow below them, recessed things carry a lit lower
lip.

#step[Implementation]

The palette, which every widget in the app now paints from:

#src("m10", "app/lib/retro.dart", lines: (9, 36))

The staggered layout, in full:

#src("m10", "app/lib/main.dart", lines: (208, 240))

The rule that decides when the panel shows itself:

#src("m10", "app/lib/main.dart", lines: (77, 91))

The lamp, which is the only part of the connection the player sees while
playing:

#src("m10", "app/lib/widgets/connection_panel.dart", lines: (14, 24))

#step[Code walkthrough]

/ `retro.dart`, lines 9–36: Four groups of colour: the shell and its
  lighter and darker mouldings, the dark parts set into it, the red caps,
  and the ink. `shellDeep` is the colour of a shadow inside a hollow,
  `shellLight` of the lip below it; using them in that order is what makes
  a stick well look sunk and a button look raised.

/ `main.dart`, line 211: One number, `cluster`, sizes everything:
  46% of the height or 21% of the width, whichever is smaller. The width
  term is what keeps the four clusters from meeting in the middle on a
  short, wide screen.

/ `main.dart`, lines 213–214: `at(x, y, child)` places a child by two
  numbers from −1 to 1 — left to right, top to bottom — within whatever
  space is left after the child is sized. The whole geometry of the
  controller is then five calls that read like a diagram.

/ `main.dart`, lines 221–240: Left stick at `(-0.98, -0.86)`, face buttons
  at `(0.98, -0.9)`, D-pad at `(-0.36, 1)`, right stick at `(0.38, 1)`.
  The two resting clusters are high and outboard, the two reached-for
  clusters are low and inboard. The D-pad is drawn 8% larger than the
  others because a cross fills less of its box than a circle does, and
  without the correction it looks smaller than it is.

/ `main.dart`, lines 77–91: The panel opens on a failure and closes on a
  connection, and `_lastStatus` is what keeps the second rule from firing
  on every notification while connected — only the change from
  not-connected to connected counts.

/ `connection_panel.dart`, lines 14–24: Green for connected, amber while
  linking or relinking, red for offline. Once connected the pill shows the
  PC's address instead of a word, because by then the useful fact is which
  machine this phone is driving.

#step[Execution]

```bash
cd app
fvm flutter test
fvm flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

#step[Expected result]

On a first run the panel is already open. Type the address, port and code,
tap *Connect*, and the panel disappears on its own, leaving a grey shell
with a green lamp at the top.

#figure(
  image("../images/controller-v3.png", width: 100%),
  caption: [The controller after this chapter: staggered clusters, a
  moulded shell, and the connection reduced to a lamp and an address.
  Taken on an Android 17 emulator, connected to the receiver on the host.],
)

#step[Verification]

*1. The pad fits on every screen.*
`every control fits, from a small phone to a tablet` builds the screen at
1280×720, 2340×1080 and 2560×1600 and fails on any overflow, which Flutter
reports as an exception rather than a failed expectation.

*2. The panel keeps out of the way, and comes back when wanted.*
`landscape screen shows the D-pad, face buttons and menu keys` checks that
a saved address means no panel; `a first run asks for the PC without being
asked` checks the opposite; and `the pill opens the panel, with the last PC
remembered` checks the address and code survive a restart.

*3. Nothing on the wire changed.* The protocol and connection tests are
untouched and still pass — 55 Flutter tests in all. Pressing every control
on the emulator against a real receiver produced exactly the ten button
names and a stream of stick positions, the same as before the reskin:

```output
DEBUG a down
DEBUG a up
DEBUG select down
DEBUG stick right -0.02 -0.40
DEBUG stick right +0.00 +0.00
```

#step[Troubleshooting]

/ The panel covers the controls and will not close: it closes on a tap
  outside the card, on the ✕, or by itself once the phone connects. If it
  reopens immediately, the connection is failing — read the red line at
  the bottom of the panel.

/ A cluster is clipped on a small phone: check the `cluster` line. Both
  terms matter; dropping the width term is what lets the controls grow
  until they overlap.

/ The shell is flat grey with no gradient: the gradient is painted behind
  `SafeArea`, not inside it. Painting it inside leaves the camera cut-out
  band a different colour.

#step[Checkpoint]

The controller looks like a controller, the connection takes up 34 points
of height when idle, and no receiver code changed. Tag: `m10`.
