#import "../lib.typ": *

= The Controller Input Protocol <ch-protocol>

A *protocol* is the contract between two programs that never share code. The
phone app is written in Dart and the receiver in Python, so the only thing they
truly share is this chapter. If both sides follow it exactly, either side can
be rewritten without touching the other.

== Design goals

+ *Readable.* You should be able to type a valid message by hand into a
  WebSocket client while debugging.
+ *Stateless messages.* Each message fully describes one change. The receiver
  never has to remember half a message.
+ *Explicit press and release.* A message says "A is now down" or "A is now
  up". It never says "A was tapped", which would force the receiver to guess
  how long to hold it.
+ *Strict.* Anything not described here is rejected. Being strict keeps the
  receiver's attack surface tiny.

== Version 1: phone → PC

Every message is one WebSocket *text* frame containing one JSON object with
exactly three fields:

```output
{"type": "button", "name": "a", "pressed": true}
```

#table(
  columns: (auto, auto, 1fr),
  [Field], [JSON type], [Allowed values],
  [`type`], [string], [`"button"`],
  [`name`], [string], [`"a"`, `"b"`, `"x"`, `"y"`, `"up"`, `"down"`, `"left"`, `"right"` (lower case, exact)],
  [`pressed`], [boolean], [`true` (button went down) or `false` (button went up)],
)

Further rules:

- Field order does not matter; field *set* does. Missing or extra fields make
  the message invalid.
- `pressed` must be a JSON boolean. `1`, `0` and `"true"` are invalid.
- A message may not exceed *256 bytes*. Real messages are about 50 bytes.
- Binary frames are invalid.

A complete press-and-release of the D-pad's left button is therefore:

```output
{"type": "button", "name": "left", "pressed": true}
{"type": "button", "name": "left", "pressed": false}
```

== Version 1: PC → phone

The receiver sends only one kind of message, and only when something is wrong:

```output
{"type": "error", "message": "unknown button name"}
```

The connection stays open after an error. A buggy message should not cost you
your controller in the middle of a game. The error text never repeats the
offending input back, so a hostile client cannot use the receiver to bounce
arbitrary text around.

There is one exception where the receiver closes the connection instead: a
frame larger than 256 bytes. The `websockets` library refuses it before our
code even sees it, and closes with WebSocket code *1009* ("message too big").

== Connection lifecycle

#table(
  columns: (auto, 1fr),
  [Event], [Receiver behaviour],
  [Connection opens], [Logs the client address. All buttons are already released.],
  [Valid message], [Writes the press or release to the virtual gamepad immediately.],
  [Invalid message], [Replies with an `error` message; ignores the input.],
  [Oversized frame], [Closes the connection with code 1009.],
  [Connection ends for any reason], [*Releases every held button*, then logs the disconnect.],
)

The last row is the protocol's safety rule. Whether the phone said goodbye
properly, crashed or walked out of Wi-Fi range, the PC ends up with no buttons
held. When the receiver notices depends on how the connection ended; see
@ch-network for ping/pong.

== Why the receiver does not trust "release" alone

You might think: if the phone always sends a release after a press, why does the
receiver need its own cleanup? Because the release may never be sent. The
app can be killed, the battery can die, or the phone can go out of range while
a finger is on the D-pad. Only the receiver is guaranteed to see the
connection end, so only the receiver can guarantee the release.

== Where the protocol lives in the code

The same contract is written twice, once per language. If you change one, change
the other:

#table(
  columns: (auto, 1fr),
  [File], [Role],
  [`receiver/phocon_receiver/protocol.py`], [Parses and validates incoming messages (@ch-validation).],
  [`receiver/phocon_receiver/gamepad.py`], [`BUTTON_CODES`, the list of allowed names (@ch-gamepad).],
  [`app/lib/protocol.dart`], [Builds outgoing messages (@ch-ws-client).],
)

Both test suites spell out the same eight names, so changing one list without
the other makes a test fail.
