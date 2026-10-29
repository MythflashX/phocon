#import "../lib.typ": *

= From Touch to Gamepad Event <ch-touch-flow>

This chapter follows a single press of the *A* button through every layer
of Phocon, naming the exact function responsible at each step. Use it as a
map: when something breaks, find the last step that still works.

== The journey of one press

#table(
  columns: (auto, auto, 1fr),
  table.header([\#], [Where], [What happens]),
  [1], [Android], [The touchscreen reports a finger going down. Flutter turns it into a `PointerDownEvent` with a unique pointer id.],
  [2], [`GameButton._down`], [Records the pointer id. Because no other finger was on the button, calls `onChanged(true)`.],
  [3], [`ControllerScreen`], [The callback calls `PhoconConnection.sendButton("a", true)`.],
  [4], [`buttonMessage`], [Encodes `{"type": "button", "name": "a", "pressed": true}`.],
  [5], [`dart:io` `WebSocket.add`], [Wraps the text in a WebSocket frame and writes it to the TCP socket.],
  [6], [Wi-Fi and TCP], [The frame travels to the PC, typically in a few milliseconds on a home network.],
  [7], [`websockets` library], [Reads the frame and yields the text from `async for raw in connection`.],
  [8], [`parse_message`], [Validates the JSON and returns `ButtonMessage(name="a", pressed=True)`.],
  [9], [`VirtualGamepad.set_button`], [Writes `EV_KEY BTN_A 1`, then `SYN_REPORT`, to the uinput device; adds `"a"` to the held set.],
  [10], [Linux kernel], [Delivers both events to every program reading `/dev/input/eventN`.],
  [11], [SDL in the game], [Translates `BTN_A` into its gamepad button `a` and gives the game a "button down" event.],
)

Releasing the button repeats steps 1–11 with a `PointerUpEvent`,
`pressed: false` and value `0`.

== The two ways a press can end

#diagram(
  flow(
    node[finger up\ or touch cancelled],
    node[`onChanged(false)`],
    node[`"pressed": false`],
    node[`EV_KEY BTN_A 0`],
  ),
  caption: [Normal release: the phone reports it.],
)

#diagram(
  flow(
    node[app killed,\ Wi-Fi lost …],
    node[connection ends],
    node[handler's\ `finally` block],
    node[`release_all()`],
  ),
  caption: [Abnormal end: the receiver cleans up on its own.],
)

Phocon needs both. The first is fast and precise. The second is the safety
net that guarantees no button stays stuck when the first cannot happen.

== Why raw pointer events instead of "tap"

Flutter's usual button widgets, such as `ElevatedButton` or a
`GestureDetector` with `onTap`, report a *tap*: they wait until the finger
lifts and then decide whether it was a tap or the start of a scroll. A game
needs to know the instant the finger lands and the instant it leaves, and a
held button must stay held. Phocon therefore uses Flutter's lowest-level touch
widget, `Listener`, which reports `PointerDownEvent`, `PointerUpEvent` and
`PointerCancelEvent` as they happen. @ch-first-button builds it.

== Where latency comes from

Step 6, the network, is usually the largest delay and the most variable one.
The receiver (steps 7–10) adds about a third of a millisecond. @ch-latency
explains how each part is measured, and which part, the phone's own, is not.
