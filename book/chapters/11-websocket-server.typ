#import "../lib.typ": *

= A Minimal WebSocket Server <ch-server>

#step[Goal]
Milestone 1: a Python program that listens on port 8765, accepts WebSocket
connections, logs every message it receives and replies `ack: <message>`.
No gamepad yet: this chapter proves the network half works on its own.

#step[Prerequisites]
- @ch-env completed: venv active, `websockets` installed.

#step[Concepts]

=== `asyncio` in five ideas

The receiver must wait for network data most of the time. `asyncio` lets one
thread wait on many things at once without blocking. If you have only written
synchronous Python (as in most Odoo code), these five ideas are enough for now:

+ *A coroutine* is a function defined with `async def`. Calling it does not run
  it; it creates a task-like object that must be awaited.
+ *`await x`* means "pause me here until `x` is ready, and let other coroutines
  run in the meantime". While our handler awaits the next message, the program
  can serve another connection.
+ *The event loop* is the scheduler that resumes paused coroutines when what they
  wait for is ready. `asyncio.run(main())` creates a loop, runs `main()` to
  completion and closes the loop.
+ *`async for`* iterates over something that produces items over time, such as
  "each message as it arrives".
+ *`async with`* is a context manager whose setup and cleanup can await. We use
  it to start the server and guarantee it shuts down cleanly.

The golden rule: *never call blocking code* (`time.sleep`, a slow file read, a
blocking socket) inside a coroutine. It freezes the whole event loop, and with
it every connection.

=== The `websockets` server API

`websockets` 17 offers several implementations. We use the asyncio one, from
`websockets.asyncio.server`, which has been the default since version 14:

- `serve(handler, host, port)` starts a server. For every new client it calls
  `handler(connection)` in a new coroutine.
- The `connection` object (`ServerConnection`) has `send()`, `recv()`,
  `remote_address`, and can be iterated with `async for`.
- When the client goes away, iteration ends. If the connection broke instead of
  closing politely, the library raises `ConnectionClosed`.

#step[Implementation]

Create the server module:

#src("m1", "receiver/phocon_receiver/server.py")

Create `__main__.py` so the package can be run with `python -m phocon_receiver`:

#src("m1", "receiver/phocon_receiver/__main__.py")

And the first automated test:

#src("m1", "receiver/tests/test_server.py")

#step[Code walkthrough]

/ Lines 9 and 11–12: A module-level logger named `phocon`, plus the default
  address and port. `0.0.0.0` accepts connections on every network interface;
  see @ch-network for what that implies.
/ Line 15, `handle_client`: The handler. `websockets` runs one copy of this
  coroutine per connected client, so two phones would get two independent
  handlers.
/ Lines 20–22: `async for message in connection` waits for each message. Text
  frames arrive as `str`. Then `await connection.send(...)` replies. Sending
  awaits because the network buffer might be full.
/ Lines 23–24: When the client vanishes without a proper close frame (Wi-Fi
  drops, the app is killed), iteration raises `ConnectionClosed`. That is
  normal for a phone, so we swallow it.
/ Lines 25–26: `finally` runs however the connection ends. This is where, in
  later milestones, all buttons will be released. Remember this spot.
/ Lines 29–32, `run_server`: `async with serve(...)` opens the listening socket
  and closes it on exit. `serve_forever()` waits until the program is stopped.
/ Lines 35–40, `main`: Configures logging, starts the event loop, and turns
  Ctrl+C (`KeyboardInterrupt`) into a clean message instead of a traceback.
/ Test, line 14: Port `0` asks the operating system for any free port, so the
  test never collides with a receiver you left running.
/ Test, line 18: `asyncio.wait_for(..., timeout=2)` makes a broken server fail
  the test after 2 seconds instead of hanging forever.

#step[Execution]

Terminal 1, start the server:

```sh
cd receiver && source .venv/bin/activate
python -m phocon_receiver
```

Terminal 2, connect with the interactive client built into `websockets`, then
type a line and press Enter:

```sh
cd receiver && source .venv/bin/activate
python -m websockets ws://127.0.0.1:8765
```

#step[Expected result]

In terminal 2:

```output
Connected to ws://127.0.0.1:8765.
> hello phocon
< ack: hello phocon
Connection closed: 1000 (OK).          <- after you press Ctrl+D
```

In terminal 1 (timestamps will differ):

```output
2026-10-28 16:03:09,606 INFO server listening on 0.0.0.0:8765
2026-10-28 16:03:09,606 INFO listening on ws://0.0.0.0:8765
2026-10-28 16:03:10,627 INFO connection open
2026-10-28 16:03:10,627 INFO client connected: ('127.0.0.1', 58686)
2026-10-28 16:03:10,628 INFO received from ('127.0.0.1', 58686): 'hello phocon'
```

The lines `server listening` and `connection open` come from the `websockets`
library's own logger; the others are ours. Press Ctrl+D in terminal 2 to
disconnect, and terminal 1 logs `client disconnected`. Press Ctrl+C in terminal
1 to stop the server.

#step[Verification]

Run the automated test:

```sh
pytest -v
```

```output
tests/test_server.py::test_server_acknowledges_message PASSED
```

*What this test proves:* a real WebSocket client can connect over a real TCP
socket, send a text message, and receive the exact acknowledgement.
*What it does not prove:* that another machine, such as your phone, can reach
the PC. Firewalls and Wi-Fi isolation only show up in the end-to-end test of a
later chapter. To check that now, run the client from another computer using
the PC's Wi-Fi address instead of `127.0.0.1`.

#step[Troubleshooting]

/ `OSError: [Errno 98] address already in use`: Another program, often an
  earlier receiver you forgot, holds port 8765. Find it with
  `ss -ltnp | grep 8765` and stop it.
/ `ConnectionRefusedError` in the client: The server is not running, or you
  typed a different port.
/ `No module named phocon_receiver`: The venv is not active, or you skipped
  `pip install -e .` in @ch-env.
/ The client hangs and never says `Connected`: Something between the machines
  is dropping packets, typically a firewall. See @ch-network.

#step[Checkpoint]
- ☐ `python -m phocon_receiver` starts and logs `listening on ws://0.0.0.0:8765`.
- ☐ The interactive client receives `ack: …` for each line you type.
- ☐ `pytest` passes.
- ☐ Commit your work: `git add -A && git commit -m "Milestone 1"`. Your files
      should now match tag `m1` of the reference repository.
