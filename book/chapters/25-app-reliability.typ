#import "../lib.typ": *

= Connection Status, Reconnection and Errors <ch-app-reliability>

#step[Goal]
The app half of milestone 5. The app:
- shows *Connected* only after the receiver's welcome proves it is a Phocon
  receiver speaking the same protocol;
- reconnects by itself after a lost connection, and says what it is doing;
- disconnects when it goes to the background and reconnects when it returns;
- explains every failure in one sentence (wrong address, refused, busy,
  wrong protocol), and never gets stuck in *Connecting…*;
- remembers the last address.

#step[Prerequisites]
- @ch-full-controller (tag `m4`) and @ch-reliability completed.

#step[Concepts]

=== The connection as a state machine

#diagram(
  flow(
    node[disconnected],
    node[connecting],
    node[connected],
    node[reconnecting],
    labels: ("Connect", "welcome", "lost"),
  ),
  caption: [The four states. From *reconnecting*, a successful attempt and welcome
  lead back to *connected*.],
)

Two flags decide where a failure leads:

/ `_wanted`: the user asked to be connected. Only then is reconnecting
  appropriate. Pressing Disconnect clears it.
/ `_suspended`: the app was hidden. The connection was closed on purpose and
  will be reopened when the app becomes visible again.

And one rule decides whether to retry: *failures after a successful connection
are retried; failures of the user's own Connect attempt are reported*. A typo in
the address should be fixed by the user, not retried forever.

=== Backoff

Retrying instantly in a tight loop wastes battery and floods the log. Phocon
waits 1 s, then 2 s, then 4 s between attempts, and keeps retrying every 4 s
until it succeeds or the user presses Disconnect.

=== Both sides ping

The receiver pings the phone (@ch-reliability). The phone also pings the PC,
by setting `pingInterval` on its `WebSocket`. If the PC vanishes, the phone
notices within a few seconds and starts reconnecting, instead of showing a
green *Connected* that no longer means anything.

=== Async races

`await` gives other code a chance to run. While `WebSocket.connect` is in
progress, the user may press Disconnect or switch apps. When the `await`
returns, the code must re-check whether the result is still wanted. The same
applies to old sockets: every callback carries the socket it belongs to, and
events from a socket that is no longer `_socket` are ignored.

Two bugs of this kind were found while building this milestone:

- *Timed-out attempts that succeed later.* `.timeout()` stops _waiting_ but
  does not cancel the connection attempt. If it completed later, the stray
  socket would sit in the receiver's only controller slot and lock out the real
  connection. The fix closes it whenever it arrives.
- *Errors nobody expected.* With the port `87651`, `WebSocket.connect` throws
  an `ArgumentError` ("Invalid port"). It was not caught, so the app stayed in
  *Connecting…* with the button disabled. The author found it by mistyping the
  port on the emulator. The fix validates input first and catches every error
  type when connecting.

#step[Implementation]

Add the shared constants to `protocol.dart`:

#src("m5", "app/lib/protocol.dart", lines: (5, 13))

Add the dependency that stores the last address:

```sh
fvm flutter pub add shared_preferences:^2.5.6
```

Replace `connection.dart`:

#src("m5", "app/lib/connection.dart")

In `main.dart`, the screen state now listens to the app lifecycle and loads and
saves the address:

#src("m5", "app/lib/main.dart", lines: (48, 98))

The status switch gains its fourth case, and the message line gets a fixed
height so that messages never move the controls under the player's thumbs:

#src("m5", "app/lib/main.dart", lines: (162, 167))
#src("m5", "app/lib/main.dart", lines: (218, 230))

The connection tests use a fake receiver: a real WebSocket server written in
Dart, inside the test:

#src("m5", "app/test/connection_test.dart")

#step[Code walkthrough]

/ `connection.dart`, lines 14–22, `validateAddress`: Rejects an empty host,
  anything containing whitespace, `/` or `:` (people paste `ws://…:8765`), and
  ports outside 1–65535.
/ Lines 25–43: The timings are constructor parameters with production
  defaults, so tests can use 100-millisecond delays.
/ Lines 64–76, `connect`: The user's attempt: validate, remember the address,
  set `_wanted`, and open without retrying.
/ Lines 95–108, `suspend`/`resume`: Called by `AppLifecycleListener`. Suspend
  closes with code 1001 ("going away") so the receiver releases everything;
  resume reopens with retry enabled.
/ Lines 118–139: The connection attempt, with the late-socket fix (line 125)
  and the catch-all (lines 135–138).
/ Lines 141–145: The race check after `await`: if the user no longer wants the
  connection, close the new socket at once.
/ Line 147: `pingInterval` makes `dart:io` ping the PC and close the socket if
  no pong arrives.
/ Lines 155–160: A second timer: the receiver has `connectTimeout` to send its
  welcome. A web server or some other program on that port will not, and gets
  reported as "did not identify as a Phocon receiver".
/ Lines 172–187: A `switch` with a guard (`when`) handles a welcome with our
  protocol version, a welcome with another version, and error reports.
/ Lines 190–199, `_onClosed`: Close code 4001 means "busy", and is not
  retried. Anything else is a lost connection and is retried.
/ Lines 202–219, `_failed`: The single place that decides between giving up
  and scheduling a retry, as described above. Line 205 ignores results of
  attempts the user has moved on from.
/ `main.dart`, lines 57–61: `onHide` fires when no part of the app is visible.
  Any button held at that moment is released, because the socket closes.
/ Lines 74–93: `SharedPreferences` stores two values. Only addresses that pass
  validation are saved.
/ Test `FakeReceiver`: `HttpServer.bind` plus `WebSocketTransformer.upgrade`
  is a WebSocket server in a few lines. It can be told to skip the welcome or
  announce another protocol version.
/ Test `until`: Polls a condition every 10 ms for up to 3 seconds. That is
  more robust than fixed sleeps on slow machines.
/ Test "busy receiver": The fake server closes with 4001 itself, which is
  exactly what the Python receiver sends.

#step[Execution]

```sh
fvm flutter test         # 26 tests
fvm flutter run
```

Then, with the receiver running, try each situation in the next section.

#step[Expected result]

#figure(
  image("../images/reconnecting.png", width: 100%),
  caption: [The receiver was stopped: the app retries on its own (top), and is
  connected again one second after the receiver restarts (bottom).],
)

#figure(
  image("../images/busy.png", width: 100%),
  caption: [A second phone is refused with a clear message. The message line
  has a fixed height, so the controls stay where they were.],
)

#step[Verification]

The author verified each behaviour on the Android emulator, with the receiver
log open:

#table(
  columns: (1fr, 1fr),
  table.header([Action], [Observed]),
  [Hold *A*, then freeze the app (`adb shell run-as io.github.mythflashx.phocon kill -STOP <pid>`)],
  [Receiver released *A* 4.8 s after the freeze. After `kill -CONT`, the app reconnected by itself 1.2 s later.],
  [Hold *Left*, press Home], [*Left* released 67 ms later; connection closed. Reopening the app reconnected within 0.5 s.],
  [Stop the receiver (SIGTERM) while connected], [App showed *Reconnecting…*; it reconnected 1 s after the receiver restarted.],
  [A second client holds the slot; tap Connect], ["Another controller is already connected to this PC."],
  [Port 87651], ["Port must be between 1 and 65535."; app stays usable.],
  [Force-stop and restart the app], [Last address and port restored.],
)

*What the tests prove:* each state transition, the busy and protocol checks, the
validation and the suspend/resume cycle, against a real WebSocket server.
*What they do not prove:* real Wi-Fi behaviour on a physical phone, such as
power saving and roaming between access points. That is in the acceptance test.

#step[Troubleshooting]

/ The app flips between *Connected* and *Reconnecting…*: The network loses
  packets for more than a few seconds at a time. Check Wi-Fi signal strength;
  move closer to the access point.
/ "Paused in background." when you did not leave the app: A system overlay,
  such as a permission dialog or the notification shade, can hide the app
  briefly. It reconnects when the app is visible again.
/ "did not identify as a Phocon receiver": Something else is listening on that
  port, or the receiver is an old milestone without the welcome message.

#step[Checkpoint]
- ☐ All 26 Flutter tests pass.
- ☐ Stopping and restarting the receiver reconnects the app without touching it.
- ☐ Leaving the app releases held buttons; returning reconnects.
- ☐ Your files match tag `m5`.
