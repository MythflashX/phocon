#import "../lib.typ": *

= The WebSocket Client <ch-ws-client>

#step[Goal]
Two Dart files: `protocol.dart`, which builds messages exactly as the receiver
expects them, and `connection.dart`, which owns the WebSocket, tracks whether
we are disconnected, connecting or connected, and explains failures in plain
language.

#step[Prerequisites]
- @ch-flutter-app completed: the placeholder app runs.
- You have read @ch-protocol.

#step[Concepts]

=== Dart for Python developers

#table(
  columns: (auto, auto, 1fr),
  table.header([Python], [Dart], [Notes]),
  [`async def` / `await`], [`Future<T> f() async` / `await`], [Same idea. A `Future` is Dart's awaitable.],
  [async iterator], [`Stream<T>`], [We receive server messages through `socket.listen(...)`, a stream callback.],
  [`Optional[str]`], [`String?`], [Dart is *null-safe*: a plain `String` can never be `null`.],
  [`json.dumps` / `json.loads`], [`jsonEncode` / `jsonDecode`], [From `dart:convert`.],
  [`except E as e`], [`on E catch (e)`], [Same semantics.],
  [`_name` convention], [`_name` is enforced], [A leading underscore makes a member private to its file.],
)

=== Why `dart:io`'s WebSocket

Dart's standard library already contains a WebSocket client in `dart:io`, so
we need no third-party package. `dart:io` is unavailable in web browsers, but
Phocon targets Android and iOS, where it works.

=== `ChangeNotifier`: state the UI can watch

`ChangeNotifier` is Flutter's simplest observable object. The class changes
its fields, calls `notifyListeners()`, and any widget listening to it rebuilds.
`PhoconConnection` extends it so the connection bar always shows the current
status without the screen polling for it.

=== The three states

#diagram(
  flow(
    node[disconnected],
    node[connecting],
    node[connected],
    labels: ("connect()", "handshake OK"),
  ),
  caption: [Connection states. Any failure, close or `disconnect()` returns to *disconnected*.],
)

#step[Implementation]

#src("m3", "app/lib/protocol.dart")
#src("m3", "app/lib/connection.dart")

And a test that pins the message format to the protocol chapter:

#src("m3", "app/test/protocol_test.dart")

#step[Code walkthrough]

/ `protocol.dart`, lines 9–12: The same eight names as the receiver's
  `BUTTON_CODES`. The `//` comment at the end of line 10 is a trick that stops
  `dart format` from putting one name per line.
/ `protocol.dart`, line 16: `assert` runs only in debug builds. A typo in a
  button name crashes during development instead of silently sending a message
  the receiver will reject.
/ `connection.dart`, line 14: A connection attempt that gets no answer, for
  example because the IP is wrong, is abandoned after 5 seconds instead of
  hanging for the operating system's much longer default.
/ Lines 25–27: `connect` refuses to run twice at once, and immediately switches
  to *connecting* so the UI can disable the button.
/ Lines 29–30: `WebSocket.connect` performs the TCP connection and the HTTP
  upgrade handshake from @ch-network. `.timeout(...)` turns a hang into a
  `TimeoutException`.
/ Lines 33–38: `listen` subscribes to messages from the receiver. `onDone`
  fires when the connection closes, from either side. `onError` fires when it
  breaks. Passing `socket` into the callbacks lets `_onClosed` ignore events
  from an old socket.
/ Lines 39–54: Three failure types, three explanations: no answer (timeout),
  no route or connection refused (`SocketException`), and something that
  answered but is not a WebSocket server (`WebSocketException`).
/ Lines 58–62, `sendButton`: Fire-and-forget. `socket.add` queues the frame and
  returns immediately, so the UI thread never waits for the network. While
  disconnected, presses are ignored. There is nothing useful to do with them.
/ Lines 64–70, `disconnect`: Updates the UI first, then closes politely with
  code 1000. The receiver's `finally` block releases all buttons.
/ Lines 72–85: Shows the receiver's `error` messages to the user. Malformed
  replies are ignored rather than crashing the app.
/ Lines 87–99, `_onClosed`: Turns a closed connection into a message. The
  `identical` check discards late events from a socket that `disconnect()`
  already dropped.

#step[Execution]

```sh
fvm flutter test test/protocol_test.dart
```

#step[Expected result]

```output
00:00 +2: All tests passed!
```

#step[Verification]

`fvm flutter analyze` must report no issues. The connection logic itself is
verified end to end in the next chapter, where a real button uses it.

*What the test proves:* the phone produces byte-for-byte the JSON shape
@ch-protocol specifies, and knows the same eight names as the receiver. *What
it does not prove:* that a real connection works. That needs a device and a
running receiver.

#step[Troubleshooting]

/ `Target of URI doesn't exist: 'package:phocon/protocol.dart'`: The
  `name:` in `pubspec.yaml` must be `phocon`, and the file must be in `lib/`.
/ `The method 'connect' isn't defined for the type 'WebSocket'`: You imported
  `dart:html` or a web package instead of `dart:io`.

#step[Checkpoint]
- ☐ `protocol_test.dart` passes.
- ☐ `fvm flutter analyze` reports no issues.
