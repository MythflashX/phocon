#import "../lib.typ": *

= Start and Select <ch-start-select>

#step[Goal]
Milestone 7: two more buttons, `BTN_START` and `BTN_SELECT`, with capsule-shaped
keys between the thumb clusters. This is the smallest possible end-to-end
change, and it is worth doing first: it walks the whole path — kernel codes,
receiver, protocol, phone, tests — in one sitting, and proves the design can be
extended without being rearranged.

#step[Prerequisites]
- The v0.1.0 controller finished (tag `v0.1.0`): @ch-acceptance.

#step[Concepts]

=== Two buttons the kernel already knows

Nothing new has to be invented. `BTN_START` (0x13B) and `BTN_SELECT` (0x13A)
sit in the same `EV_KEY` range as `BTN_A`, next to the codes from
@ch-input. Adding them is one line each in `BUTTON_CODES`, because the
whole receiver is written in terms of that table: the capability list, the
validator's allow-list and `set_button` all read it.

#tip[A table that several parts of a program read, instead of each keeping its
own copy, is why this feature is two lines of real code. When adding something
takes edits in five places, the table is missing.]

=== What the labels mean elsewhere

SDL reports these two as `start` and *`back`*, not "select". Controllers have
called them Select, Back, View, Share and Create over the years; the kernel
code is the stable name, and every layer above it chooses a label.

#table(
  columns: (auto, auto, auto, 1fr),
  table.header([Phocon], [Linux code], [SDL], [Usually printed on the pad]),
  [`start`], [`BTN_START`], [`start`], [Start, Menu, Options, ☰],
  [`select`], [`BTN_SELECT`], [`back`], [Select, Back, View, Share],
)

=== A circle is a capsule

The face buttons are round; Start and Select are little capsules. Rather than
write a second button widget, `GameButton` gains one optional `width`, and its
circle becomes a rounded rectangle whose corner radius is half its height. When
width equals height that rounded rectangle *is* a circle, so the face buttons
are unchanged, and one widget with one set of press-and-release rules draws
both shapes.

A longer label needs one more guard: `FittedBox` scales "SELECT" down if it
would not fit, instead of letting it overflow.

=== Where to put them

Between the thumbs, smaller than the face buttons. Both decisions are about
mistakes rather than taste: the middle of the screen is the one region a thumb
never crosses during play, and a small target is harder to hit by accident.
Pausing a game you were winning is a worse failure than taking an extra moment
to aim.

#step[Implementation]

The two new entries, and the comment that explains the naming:

#src("m7", "receiver/phocon_receiver/gamepad.py", lines: (10, 23))

The phone's list of names must match the receiver's exactly:

#src("m7", "app/lib/protocol.dart", lines: (15, 20))

`GameButton` with its new `width`, and the capsule cluster:

#src("m7", "app/lib/widgets/game_button.dart", lines: (1, 33))
#src("m7", "app/lib/widgets/menu_buttons.dart")

#step[Code walkthrough]

/ `gamepad.py`, lines 20–23: Two entries. Because `capabilities` is built from
  `BUTTON_CODES.values()`, the device now declares ten buttons without another
  edit, and `parse_message` rejects everything that is not one of the ten.
/ `game_button.dart`, `width`: Nullable, defaulting to `size`. Callers that
  want a circle pass nothing.
/ `borderRadius: BorderRadius.circular(widget.size / 2)`: Half the *height*,
  so a wide button gets semicircular ends and a square one is a circle.
/ `FittedBox(fit: BoxFit.scaleDown)`: Shrinks the label only when it does not
  fit; "A" is untouched, "SELECT" is reduced on a narrow capsule.
/ `menu_buttons.dart`, `height = size / 3`: The cluster's width is the unit;
  each capsule is a third as tall as it is wide, and the gap between them is
  0.6 of that height.
/ `main.dart`: `MenuButtons` goes between the D-pad and the face buttons, and
  the cluster size drops from 0.4 to 0.33 of the width to make room.

#step[Execution]

```sh
cd receiver && .venv/bin/pytest -q
cd ../app && fvm flutter test
```

#step[Expected result]

`60 passed` on the receiver side and `28` Flutter tests, including the new
`menu_buttons_test.dart`, and a controller with two grey capsules in the
middle.

#step[Verification]

*1. The kernel sees the right codes.* `test_start_and_select_reach_the_kernel`
creates the real device through `/dev/uinput` and reads back
`BTN_START` and `BTN_SELECT`, down and up.

*2. Over the wire, in the real receiver process.*
`test_menu_keys_travel_from_websocket_to_kernel` starts
`python -m phocon_receiver`, connects a WebSocket client, sends the four
messages the app would send, and reads the four events from the device. This
is the check that needs no phone.

*3. What a game sees.* With `tools/sdl2_gamepad_check.py` watching and
`scripts/press_demo.py` pressing every button, SDL 2.32 chose this mapping for
the ten-button device:

```output
mapping: {'a': 'b0', 'b': 'b1', 'x': 'b2', 'y': 'b3',
          'back': 'b4', 'start': 'b5',
          'dpup': 'b6', 'dpdown': 'b7', 'dpleft': 'b8', 'dpright': 'b9', ...}
```

and reported button 6 (`SDL_CONTROLLER_BUTTON_START`) and button 4
(`..._BACK`) when the demo pressed `start` and `select`. SDL assigned the
labels by itself, from the kernel codes alone: no mapping string had to be
written or installed.

#step[Troubleshooting]

/ The app sends `start` but the receiver answers `unknown button name`: The
  two lists have drifted apart. `protocol.dart` and `BUTTON_CODES` must hold
  the same ten names; the test `the phone knows the same ten buttons as the
  receiver` exists to catch exactly this.
/ A game ignores Start: Many games read Start through their own key bindings,
  not the gamepad. Check with `sdl2_gamepad_check.py` first: if SDL reports
  it, the gamepad side is correct.
/ The capsule's label is clipped: `FittedBox` is missing, or the capsule is
  inside a widget that gives it unbounded width.

#step[Checkpoint]
- ☐ `evtest` shows `BTN_START` and `BTN_SELECT`.
- ☐ SDL's mapping contains `start` and `back`.
- ☐ Both test suites pass.
- ☐ Your files match tag `m7`.
