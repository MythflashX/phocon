#import "../lib.typ": *

= Connecting the Server to the Gamepad <ch-receiver>

#step[Goal]
The receiver half of milestone 3. `python -m phocon_receiver` creates the
virtual gamepad, accepts WebSocket clients, turns every valid message into a
real button event, answers invalid messages with an error, and releases every
held button when a client disconnects, however it disconnects.

#step[Prerequisites]
- @ch-validation completed: `parse_message` and its tests pass.

#step[Concepts]

=== One gamepad, many handlers

The gamepad must exist _before_ any phone connects. Games often only scan for
controllers when they start, so a gamepad that appears and disappears with
each connection would be easy to miss. The receiver therefore creates one
`VirtualGamepad` at start-up and keeps it for its whole life. Each
connection's handler uses that shared object.

`websockets` calls the handler with a single argument, the connection. To hand
the gamepad to it as well, we use a *closure*: `make_handler(gamepad)`
defines `handle_client` inside itself, so `handle_client` can see `gamepad`,
and returns it.

=== `finally` is the safety net

Python runs a `finally` block whether the `try` block finished normally,
raised an exception, or was cancelled. Putting `release_all()` there is what
turns "the phone should send releases" into "no button can stay stuck".

=== Fakes make the server testable anywhere

The server tests use a `FakeGamepad` that only records what it was asked to
do. The server cannot tell the difference, because Python checks for methods,
not types ("duck typing"). These tests run on machines without `/dev/uinput`,
and they let us assert the exact sequence of calls.

#step[Implementation]

Replace `server.py` with the milestone 3 version:

#src("m3", "receiver/phocon_receiver/server.py")

Replace `tests/test_server.py`. The milestone 1 "ack" test no longer applies:

#src("m3", "receiver/tests/test_server.py")

#step[Code walkthrough]

/ Lines 20–23: `make_handler` is the closure described above. Each call to
  `handle_client` is one phone connection.
/ Lines 27–35: For every message: validate, and on failure log a warning,
  send an `error` reply, and `continue` with the next message. The connection
  survives bad input.
/ Line 36: Individual presses are logged at `DEBUG` level. At `INFO` level
  they would flood the terminal during play.
/ Line 37: Only a validated `ButtonMessage` reaches the gamepad.
/ Lines 40–43: The `finally` safety net, as described above.
/ Lines 51–53: `max_size=MAX_MESSAGE_BYTES` tells `websockets` to reject large
  frames itself, with close code 1009. This is a second, earlier wall in front
  of `parse_message`'s own size check.
/ Lines 62–67: The gamepad is created before the network is opened. If uinput
  is unavailable we print the friendly `GamepadUnavailable` message and exit
  with status 1, instead of starting a server that cannot do anything.
/ Lines 72–75: Binding fails with `OSError` when the port is taken. Most often
  this is a receiver you forgot to stop.
/ Lines 76–77: Closing the gamepad releases held buttons and removes the
  device, on every exit path.
/ Test `run_session`: Starts a real server on a free port, runs one scripted
  client `session`, then waits 0.1 s so the server-side `finally` has run
  before the test inspects the fake.
/ Test `test_disconnect_releases_held_buttons`: The client presses `left` and
  disconnects without releasing it. The fake must record `release_all`.
/ Test `test_oversized_frame_closes_connection_with_1009`: Sends 257 bytes and
  checks the close code the client received.

#step[Execution]

Terminal 1:

```sh
python -m phocon_receiver
```

Terminal 2: watch the gamepad, choosing *Phocon Virtual Gamepad* from the list:

```sh
python -m evdev.evtest
```

Terminal 3: play the phone's part by typing protocol messages by hand:

```sh
python -m websockets ws://127.0.0.1:8765
```

Then type these three lines into terminal 3:

```output
{"type": "button", "name": "a", "pressed": true}
{"type": "button", "name": "a", "pressed": false}
{"type": "button", "name": "start", "pressed": true}
```

#step[Expected result]

`evtest` shows `BTN_A` value `1`, then value `0`. The client shows a reply to the
third line only:

```output
< {"type": "error", "message": "unknown button name"}
```

The receiver logs (timestamps omitted):

```output
INFO created virtual gamepad at /dev/input/event17
INFO listening on ws://0.0.0.0:8765
INFO client connected: ('127.0.0.1', 56154)
WARNING rejected message from ('127.0.0.1', 56154): unknown button name
```

Now send a press _without_ a release, then disconnect the client with Ctrl+D.
`evtest` shows the release arrive by itself, and the receiver logs
`client disconnected: … (all buttons released)`.

#step[Verification]

```sh
pytest -v
```

All 46 tests must pass: 3 gamepad, 39 protocol and 4 server. *What the server
tests prove:* valid messages reach the gamepad in order, invalid ones get an
error reply without closing the connection, oversized frames close it with
1009, and every disconnect ends with `release_all`. *What they do not prove:*
that the phone app sends correct messages. That is Part III.

#step[Troubleshooting]

/ `ERROR cannot create virtual gamepad: … Permission denied`: See the uinput
  permissions in @ch-gamepad.
/ `ERROR cannot listen on 0.0.0.0:8765: … address already in use`: Another
  receiver is running. `ss -ltnp | grep 8765` shows its process id.
/ The receiver ignores Ctrl+C when started in the background: Background jobs
  do not receive the terminal's interrupt signal. Stop them with
  `kill <pid>`.
/ A test hangs: `asyncio.wait_for` limits each wait to 2 seconds. If a test
  still hangs, a server is probably stuck in `serve_forever`; run pytest with
  `-x -v` to find which one.

#step[Checkpoint]
- ☐ Hand-typed messages press and release `BTN_A` in `evtest`.
- ☐ An invalid message produces an `error` reply and the connection stays open.
- ☐ Disconnecting mid-press releases the button.
- ☐ `pytest` reports 46 passed, 0 skipped.

#note[*Known limitation at this milestone:* if two clients connect at once,
they share one gamepad, and when either disconnects, the other's held buttons
are released too. @ch-reliability fixes this.]
