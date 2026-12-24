#import "../lib.typ": *

= Shoulders <ch-shoulders>

#step[Goal]

Add L1, R1, L2 and R2, and find out what a game makes of a trigger that
cannot be squeezed halfway.

#step[Prerequisites]

Milestone 10, for the staggered layout the four new keys have to fit into.
The receiver work is one table entry each.

#step[Concepts]

*Two pairs, not four buttons.* The kernel names them in pairs: `BTN_TL` and
`BTN_TR` are the bumpers — the keys a modern pad puts under the index
fingers — and `BTN_TL2` and `BTN_TR2` are the triggers behind them. Phocon
calls them L1/R1 and L2/R2, the names printed on the pads most people have
held.

*A trigger is an axis, except here.* On a real pad a trigger reports how
far it has been squeezed: an axis from released to fully pressed, which is
why a racing game can hold half throttle. A finger on glass has no such
measurement to give. Reporting a made-up middle value would be worse than
reporting none, so Phocon sends the two triggers as buttons and lets the
layer above decide what that means. SDL decides sensibly: it still presents
them to a game as the trigger axes, reading either 0 or full scale. A game
that reads `lefttrigger` gets a number it understands, and a game that
reads it as a button gets a button.

*The top corners are the only shoulders a phone has.* Hold a phone in
landscape and the index fingers are behind the glass, not on it. The
corners above the thumbs are the nearest thing: reachable by sliding a
thumb up, far from the clusters that get used continuously, and empty in
the layout from @ch-shell. The trigger goes above the bumper, matching the
pads being copied, where the trigger is the one further from the palm.

*The raw button numbers are not an interface.* Adding four kernel codes
changed which index SDL gives Start and Select — they were `b4` and `b5`,
and they are now `b8` and `b9`. Nothing is broken, because games read the
*names* SDL derives, and those did not move. Anything that hard-codes a
button index will break on the next milestone that adds a key; that is a
reason not to hard-code one.

#step[Implementation]

The receiver's table, which drives the device's capabilities, the
protocol's validation and the dispatch in one place:

#src("m11", "receiver/phocon_receiver/gamepad.py", lines: (14, 35))

The phone's list, which has to agree with it exactly:

#src("m11", "app/lib/protocol.dart", lines: (17, 23))

The widget — two pills, trigger above bumper, mirrored for the right hand:

#src("m11", "app/lib/widgets/shoulder_buttons.dart", lines: (34, 54))

And where they go:

#src("m11", "app/lib/main.dart", lines: (221, 250))

#step[Code walkthrough]

/ `gamepad.py`, lines 31–34: Four entries. Because every other part of the
  receiver reads this table — `UInput` capabilities at startup, the name
  check in `parse_message`, the lookup in `set_button` — four lines are the
  entire receiver change for this milestone.

/ `protocol.dart`, lines 17–23: The same fourteen names in the same order.
  An `assert` in `buttonMessage` catches a name the receiver would reject,
  in debug builds, before it reaches the wire.

/ `shoulder_buttons.dart`, lines 35 and 42: The pill is roughly a third as
  tall as it is wide, and charcoal rather than red: these are not action
  buttons, and colouring them like A and B would invite the thumb to treat
  them as such.

/ `shoulder_buttons.dart`, lines 47–52: `side` is `'l'` or `'r'`; it picks
  which edge the pair aligns to and builds both names, the trigger first.
  One widget, two instances, no duplicated layout.

/ `main.dart`, lines 223–240: Both pairs are pinned to the top corners,
  `(-1, -1)` and `(1, -1)`, at 62% of the cluster size.

/ `main.dart`, lines 241–250: The left stick and the face buttons moved
  down — to `-0.1` and `-0.15` from nearly `-1` — because the corners they
  used to occupy now belong to the shoulders.

#step[Execution]

```bash
cd receiver && .venv/bin/pytest -q
cd ../app && fvm flutter test && fvm flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

#step[Expected result]

Four pills in the corners, and a game that sees a full modern pad.

#figure(
  image("../images/controller-v4.png", width: 100%),
  caption: [The controller with its shoulders: L2 over L1, R2 over R1, and
  the clusters beneath them moved down. Connected to the receiver on the
  host, on an Android 17 emulator.],
)

#step[Verification]

*1. The kernel sees the right four codes.*
`test_the_shoulders_reach_the_kernel` presses all four on the virtual
gamepad and reads `BTN_TL`, `BTN_TR`, `BTN_TL2`, `BTN_TR2` back from
`/dev/input`. `test_shoulders_travel_from_websocket_to_kernel` does the
same through the real receiver process and a real WebSocket.

*2. A game sees two shoulders and two triggers.* With the app connected,
`tools/sdl2_gamepad_check.py` pressing L1, R1, L2, R2 in that order:

```output
GAMEPAD ADDED: Phocon Virtual Gamepad
mapping: {... 'leftshoulder': 'b4', 'rightshoulder': 'b5',
          'lefttrigger': 'b6', 'righttrigger': 'b7' ...}
leftshoulder down
leftshoulder up
rightshoulder down
rightshoulder up
axis lefttrigger 32767
axis lefttrigger 0
axis righttrigger 32767
axis righttrigger 0
```

The triggers arrive as axis motion at full scale, exactly as argued above,
without a line of mapping configuration anywhere.

*3. They are where they should be, on every screen.* The screen test now
looks for `L1`, `L2`, `R1` and `R2` as well, and
`the left pair is the trigger over the bumper` checks the order by
comparing the two pills' positions rather than trusting the code that
builds them.

#step[Troubleshooting]

/ A game ignores L2 and R2: it is probably reading the triggers as axes and
  waiting for a value between the ends. There is nothing to send it; map
  the action to a bumper instead.

/ Start and Select stopped working in a game: it has a saved mapping by
  button *index*. Re-detect the pad in the game's settings — the index
  moved when the shoulders were added, the name did not.

/ `unknown button name` in the receiver log: the app is newer than the
  receiver. Both read the same fourteen names, and only the receiver's
  table decides.

#step[Checkpoint]

Fourteen buttons and two sticks, all of them verified from the phone to
the kernel and from the kernel to SDL. Tag: `m11`.
