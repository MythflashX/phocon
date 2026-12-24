#import "../lib.typ": *

= Analog Sticks <ch-sticks>

#step[Goal]
Milestone 8: two on-screen thumbsticks, reported to Linux as absolute axes and
picked up by SDL as `leftx`/`lefty` and `rightx`/`righty`. Unlike every control
so far, a stick has no "pressed": it has a *position*, and that single
difference reaches into the kernel capabilities, the wire protocol, the
validator and the network budget.

#step[Prerequisites]
- @ch-start-select completed (tag `m7`).

#step[Concepts]

=== A button is a state, an axis is a number

`EV_KEY` events carry 0 or 1. A stick needs `EV_ABS`, whose events carry a
number inside a range the device declares when it is created. Declaring it is
not optional: a device that writes `ABS_X` without announcing `ABS_X` is
ignored, and a range left at its default makes every game's calibration wrong.

#table(
  columns: (auto, auto, 1fr),
  table.header([Field], [Phocon's value], [Why]),
  [`min`, `max`], [−32768, 32767], [What real pads report; SDL passes it
    through unchanged, so games need no special case.],
  [`fuzz`], [0], [The kernel would otherwise smooth the values. The phone
    sends exact numbers; there is no electrical noise to filter.],
  [`flat`], [0], [The dead zone lives on the phone, where the thumb is
    (below). Declaring it twice would square it.],
  [`resolution`], [0], [Only meaningful for physical units such as a
    touchpad's millimetres.],
)

The axis pairs are fixed by the kernel's gamepad specification:
`ABS_X`/`ABS_Y` are the left stick, `ABS_RX`/`ABS_RY` the right one. Positive
is right and down — *down*, like screen coordinates, so the phone sends what
it measures without flipping a sign anywhere.

=== One message for both axes

@ch-limits sketched a per-axis message, `{"type": "axis", "name": "lx",
"value": 0.42}`. This edition sends both axes together instead:

```json
{"type": "stick", "name": "left", "x": -0.5, "y": 0.25}
```

because a diagonal is one event in the player's hand and should be one event in
the game's. Two separate messages can be split across packets, and a game
polling in between sees a position the thumb was never in: pushed fully left,
then an instant later left-and-down. The receiver writes both axes and then
calls `syn()` once, which is the kernel's way of saying "these belong
together".

=== The dead zone belongs on the phone

A thumb resting on glass still wobbles by a pixel or two. Inside 15 % of the
radius the widget reports exactly zero. Outside it, the magnitude grows from 0
at the dead zone's edge to 1 at the rim, rather than jumping straight to 0.15:
small movements stay small, which is what makes slow walking possible.

#diagram(
  flow(
    node[touch\ position],
    node[offset from\ centre],
    node[dead zone?\ → 0],
    node[rescale\ 0 … 1],
    node[round to\ 2 decimals],
  ),
  caption: [From a thumb on glass to a number on the wire.],
)

=== Rate limiting, or a packet per pixel

A dragging finger produces touch events as fast as the screen samples, 120 or
240 times a second on a modern phone. Each one would be a Wi-Fi packet, and a
game that polls at 60 Hz would throw most of them away. The widget therefore
reports at most once per 16 ms, and when the limit holds a report back it keeps
only the *newest* position, never a queue: stale positions are worthless.

Two moments ignore the limit: touching down and letting go. Those are the
instants the player feels, and a release that waited 16 ms is a character that
kept walking.

#warn[A stick left deflected when the phone vanishes is worse than a stuck
button: the character keeps moving with nothing on screen to explain it. Every
path that releases buttons — disconnect, ping timeout, SIGTERM, the app going
to the background — must also centre the sticks.]

=== Validating a number is not validating a flag

`pressed` could only be `true` or `false`. A coordinate needs four checks, and
one of them is easy to miss:

+ It must be a number, and *not a bool*: in Python `True` is an `int`.
+ It must be *finite*. `json.loads` happily parses `NaN` and `Infinity`, and
  `-1.0 <= NaN <= 1.0` is `False`, so a naive range check written the other
  way round (`if value > 1 or value < -1: reject`) lets `NaN` through.
+ It must lie between −1 and 1.
+ It is then stored as a `float`, whatever JSON called it.

#step[Implementation]

The axes, their range, and the scaling to the kernel's integers:

#src("m8", "receiver/phocon_receiver/gamepad.py", lines: (29, 45))

Declaring the axes when the device is created:

#src("m8", "receiver/phocon_receiver/gamepad.py", lines: (55, 67))

Moving a stick, and centring everything on the way out:

#src("m8", "receiver/phocon_receiver/gamepad.py", lines: (99, 124))

Validating a position:

#src("m8", "receiver/phocon_receiver/protocol.py", lines: (84, 104))

The server now dispatches on the message type instead of assuming a button:

#src("m8", "receiver/phocon_receiver/server.py", lines: (58, 75))

On the phone, the geometry is a pure function, as the D-pad's was:

#src("m8", "app/lib/widgets/analog_stick.dart", lines: (18, 33))

and the rate limit is three fields and two short methods:

#src("m8", "app/lib/widgets/analog_stick.dart", lines: (58, 112))

#step[Code walkthrough]

/ `gamepad.py`, `scale_axis`: Multiplies by `AXIS_MAX` and clamps. Clamping is
  not redundant with the protocol's range check: it keeps the kernel safe even
  if a future caller skips validation.
/ `set_stick`: Two `write` calls, one `syn()`. The `_deflected` set remembers
  which sticks are away from centre.
/ `release_all`: Buttons first, then every deflected stick's two axes, then a
  single `syn()`. A stick that was already centred is not written at all —
  and the kernel would drop such a write anyway, which the test
  `test_an_axis_write_that_changes_nothing_produces_no_event` pins down.
/ `protocol.py`, `_axis`: The four checks above, in that order, each with its
  own message so the app can show the player something useful.
/ `server.py`, `match message`: Structural pattern matching binds the fields
  and keeps the two cases symmetrical. Adding a third message type later is a
  third `case`, not a chain of `isinstance`.
/ `analog_stick.dart`, `stickVector`: Dead zone, then
  `(reach - deadZone) / (1 - deadZone)`, which maps the ring between the dead
  zone and the rim onto 0 … 1. A thumb dragged past the rim stays at 1, like a
  real stick against its gate.
/ `_reported` starts at `Offset.zero`: the receiver's axes are already
  centred, so putting a thumb down in the middle of the pad sends nothing.
/ `_publish`: `immediately` for down and up; otherwise either report now or
  set `_pending` and let the cooldown timer send the newest value.
/ `_report`: Returns early when the position has not changed, so a thumb
  held still is silent.
/ `_up` passes `Offset.zero` to `_publish`, not a touch position to `_move`:
  letting go means the centre, not wherever the finger happened to be.

#step[Execution]

```sh
cd receiver && .venv/bin/pytest -q
cd ../app && fvm flutter test
```

#step[Expected result]

`93 passed` on the receiver and 48 Flutter tests, among them thirteen for the
stick: its geometry, its rate limit, and every way it must return to centre.

#step[Verification]

*1. The axes exist, with the right range.*
`test_device_exposes_both_sticks_with_the_expected_range` reads the real
device's capabilities back through `evdev` and checks all four axes, their
range, and that `fuzz` and `flat` are 0.

*2. A position reaches the kernel, on both axes, in one go.*
`test_a_stick_position_reaches_the_kernel_on_both_axes`.

*3. Nothing stays deflected.*
`test_a_stick_is_centred_when_the_phone_disconnects` runs the real receiver
process, pushes the left stick to its corner over a WebSocket, then closes the
socket and reads the two centring events from the device.

*4. What a game sees.* With `tools/sdl2_gamepad_check.py` watching, a script
moved each stick to its extremes. SDL 2.32 mapped the device by itself:

```output
mapping: {... 'leftx': 'a0', 'lefty': 'a1', 'rightx': 'a2', 'righty': 'a3', ...}
axis leftx 32767
axis lefty -32767
axis rightx -32767
axis righty 16384
```

`lefty -32767` is the stick pushed *up*: on the wire that was `y: -1.0`, and
the sign survives the whole path unchanged.

#step[Troubleshooting]

/ The game sees no sticks, only buttons: The axes were written but not
  declared. Check the `EV_ABS` entry in `capabilities`, and that each axis
  comes with an `AbsInfo`.
/ The character drifts when nobody is touching the phone: Either the dead zone
  is too small, or something is reporting a non-zero position on release.
  `evtest` shows which axis; the widget's `_up` path is where to look.
/ Movement is coarse or stepped: The two-decimal rounding is 200 steps per
  axis, far finer than a thumb; coarse movement is more likely a game's own
  dead zone, or `fuzz` left non-zero.
/ Wi-Fi gets busy while a stick moves: Raise `minInterval`. 16 ms is one
  report per frame at 60 Hz; 33 ms is usually indistinguishable in play.

#step[Checkpoint]
- ☐ `evtest` shows `ABS_X`, `ABS_Y`, `ABS_RX`, `ABS_RY` with range
  −32768 … 32767.
- ☐ SDL's mapping contains `leftx`, `lefty`, `rightx`, `righty`.
- ☐ Closing the app while a stick is deflected centres it.
- ☐ Your files match tag `m8`.
