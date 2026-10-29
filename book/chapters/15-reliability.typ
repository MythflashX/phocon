#import "../lib.typ": *

= Disconnects, Timeouts and Safe Shutdown <ch-reliability>

#step[Goal]
The receiver half of milestone 5. By the end:
- a phone that *vanishes* (Wi-Fi gone, battery dead, app frozen) has its
  buttons released within *5 seconds*;
- only *one phone* controls the gamepad; a second is refused with a clear reason;
- every accepted phone first receives a *welcome* naming the protocol version;
- Ctrl+C and `kill` (SIGTERM) shut down cleanly, releasing everything;
- `--host`, `--port` and `--verbose` options exist, and the receiver prints the
  address to type on the phone.

#step[Prerequisites]
- @ch-receiver completed (tag `m3`).

#step[Concepts]

=== Three ways a connection can end

#table(
  columns: (auto, 1fr, auto),
  table.header([How], [What the receiver sees], [Release after]),
  [Polite close (Disconnect button, app closed normally)], [A WebSocket close frame], [immediately],
  [Abrupt close (app killed, crash)], [The phone's OS closes the TCP socket (FIN or RST)], [immediately],
  [Vanishing (Wi-Fi lost, battery dead, phone frozen)], [*Nothing at all.* TCP cannot tell a silent peer from a dead one.], [ping timeout],
)

The third case is why WebSocket has ping and pong. The receiver sends a ping
every `PING_INTERVAL`; a live phone answers automatically. If no pong arrives
within `PING_TIMEOUT`, the connection is declared dead.

=== The hidden third timeout

When the author first set the ping interval and timeout to 2 seconds each, a
test that simulated a vanished phone failed: the buttons were released after
about *14* seconds, not 4. The library's debug log showed why:

```output
  547 websockets.server - timed out waiting for keepalive pong
  547 websockets.server > CLOSE 1011 (internal error) keepalive ping timeout
  547 websockets.server = connection is CLOSING
10548 websockets.server = connection is CLOSED
```

After the missed pong, `websockets` politely sends a close frame and waits
`close_timeout`, 10 seconds by default, for the phone to confirm. A vanished
phone never confirms. Only then does the handler's `async for` end and its
`finally` block run. Setting `close_timeout` to 1 second fixes it, so the worst
case becomes 2 + 2 + 1 = *5 seconds*. Tests that simulate failures find bugs
that tests of the happy path never will.

=== One controller at a time

Two phones on one gamepad is confusing, and worse, it breaks the safety net:
when either phone disconnects, `release_all()` would also release the buttons
the _other_ phone is holding. The receiver therefore keeps one `active`
connection. A second phone is closed immediately with WebSocket close code
*4001*. RFC 6455 reserves 4000–4999 for applications' own meanings, and the
app turns 4001 into "Another controller is already connected".

#note[An earlier version used code 1013 ("try again later"). It is registered
for this meaning, but Dart's WebSocket implementation refuses to _send_ it,
calling it reserved. Codes from the private range work everywhere.]

=== Signals

`kill <pid>` and systemd's stop send *SIGTERM*; Ctrl+C sends *SIGINT*.
Python's default for SIGTERM is to die on the spot, without running `finally`
blocks, so held buttons would only be removed with the device. With
`loop.add_signal_handler`, both signals instead complete a future the server is
waiting on, and the program leaves `async with serve(...)` normally. That closes
every connection, runs every handler's `finally`, and finally closes the
gamepad.

=== Which address should the phone use?

A PC has many addresses: Wi-Fi, Ethernet, Docker bridges, VPN tunnels. The
author's first attempt asked the kernel which address it would use to reach the
internet, and got `172.18.0.1`, a VPN tunnel, because the VPN captures the
default route. The final version asks iproute2's `ip -j address` for JSON and
lists only interfaces whose names start with `wl` (Wi-Fi), `en` or `eth`
(Ethernet).

#step[Implementation]

Add the welcome and error builders to the end of `protocol.py`, and import
`DEVICE_NAME` next to `BUTTON_CODES`:

#src("m5", "receiver/phocon_receiver/protocol.py", lines: (59, 67))

The new `server.py`:

#src("m5", "receiver/phocon_receiver/server.py")

The server tests gain a welcome check, the busy rule, a silent client, and the
address listing:

#src("m5", "receiver/tests/test_server.py")

And a new test file that runs the real receiver as a separate process:

#src("m5", "receiver/tests/test_receiver_process.py")

#step[Code walkthrough]

/ Lines 28–35: The three timing constants and the reasoning above, kept next to
  the numbers so nobody "tidies" `CLOSE_TIMEOUT` away.
/ Line 44: `active` lives in `make_handler`'s scope. Line 47's `nonlocal` lets
  the inner function assign to it; without it, Python would create a new local
  variable.
/ Lines 49–52: A second phone is refused before it is welcomed.
/ Line 57: The welcome is the first message on every accepted connection.
/ Line 71: The slot is freed in `finally`, so a crashed handler can never lock
  out future phones.
/ Lines 83–105, `lan_addresses`: Runs `ip -j -4 address show up`, parses the
  JSON, and filters by interface name. Any failure, such as `ip` missing,
  unexpected output or a timeout, returns an empty list: the hint is a
  convenience and must never stop the receiver.
/ Lines 109–118: A future that the signal handlers complete. `request_stop`
  ignores a second Ctrl+C instead of raising "future already done".
/ Lines 122–130: The three timeouts are passed to `serve`.
/ Lines 137–140: The server simply waits for the stop request. Leaving the
  `async with` block closes all connections; the comment records that this is
  what releases buttons on shutdown.
/ Lines 143–159, `parse_args`: Standard `argparse`. `%(default)s` puts the
  default value into the help text.
/ Lines 168–169: `--verbose` turns on our press-by-press DEBUG log, but the
  `websockets` library stays at INFO; its DEBUG output prints every frame.
/ Lines 176–184: `OSError` from binding is still reported cleanly. `stopped` is
  logged only after the gamepad is closed.
/ Test `test_silent_client_is_dropped_by_ping_timeout`: A raw TCP client sends
  a hand-written WebSocket handshake (the same text as in @ch-network), reads
  the `101` response, then goes silent. With 0.2-second timeouts, the fake
  gamepad must see `release_all` within a second.
/ Test `test_second_controller_is_refused_and_first_keeps_its_buttons`: The
  second phone gets close code 4001, and the first phone's held *X* is _not_
  released.
/ Test `test_lan_addresses_lists_only_physical_interfaces`: Replaces
  `subprocess.run` with a fake (pytest's `monkeypatch`) returning sample JSON
  with loopback, Docker, VPN, Wi-Fi and Ethernet entries.
/ `test_receiver_process.py`, `KeyRecorder`: Reads the real gamepad in a thread
  _while_ the receiver runs. Once a device is destroyed, the kernel answers
  "no such device" even for events still queued, so reading afterwards loses
  them. The author's first version of this test made exactly that mistake.
/ `test_sigterm_releases_held_buttons_and_exits_cleanly`: Holds *A* through a
  real WebSocket, sends SIGTERM to the receiver process, and requires: exit
  code 0, `BTN_A` down then up on the real device, and `stopped` in the log.

#step[Execution]

```sh
phocon-receiver --help
phocon-receiver --verbose
```

In a second terminal, simulate two phones:

```sh
python -m websockets ws://127.0.0.1:8765     # first: receives the welcome
python -m websockets ws://127.0.0.1:8765     # second, in a third terminal: refused
```

#step[Expected result]

```output
INFO created virtual gamepad at /dev/input/event17
INFO listening on ws://0.0.0.0:8765
INFO phone can connect to 192.168.200.186 port 8765 (wlan0)
INFO client connected: ('127.0.0.1', 56972)
WARNING refused ('127.0.0.1', 42942): a controller is already connected
```

The first client prints
`< {"type": "welcome", "protocol": 1, "device": "Phocon Virtual Gamepad"}`;
the second is disconnected with `4001 (private use) another controller is
connected`. Press Ctrl+C in the receiver: it logs `stopping`, then `stopped`.

#step[Verification]

```sh
pytest -v        # 54 passed
```

*What these tests prove:* the welcome, the busy rule, release on a silent
client, and clean SIGTERM shutdown with real kernel events. *What they do not
prove:* the exact 5-second figure with production timings on a real phone.
The silent-client test uses 0.2-second settings to stay fast. @ch-test-recovery
measures the real timings on an Android device.

#step[Troubleshooting]

/ Ctrl+C prints nothing and does not stop: The receiver was started in the
  background of a non-interactive shell, which ignores SIGINT. Use
  `kill <pid>`; SIGTERM is handled the same way.
/ No `phone can connect to …` line: Either `--host` is set to one address, or
  `ip` lists no `wl*`/`en*`/`eth*` interfaces (for example, unusual names on
  some systems). Use `ip -brief -4 address` to find the address yourself.
/ The phone keeps getting "Another controller is already connected": Another
  phone, or a test client you forgot, holds the slot. It is released within 5
  seconds of that client disappearing.

#step[Checkpoint]
- ☐ A second client is refused with 4001 while the first keeps working.
- ☐ Ctrl+C and `kill` both log `stopped` and release held buttons.
- ☐ `pytest` reports 54 passed and none skipped.
- ☐ Commit; together with @ch-app-reliability, your files match tag `m5`.
