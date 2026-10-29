#import "../lib.typ": *

= Measuring Latency <ch-latency>

"Does it feel laggy?" is not a measurement. This chapter splits Phocon's delay
into parts that can each be measured reproducibly, and records what was
measured and what was not.

== Where the time goes

#diagram(
  flow(
    node[touch\ → Flutter event],
    node[Flutter\ → socket write],
    node[Wi-Fi\ one way],
    node[receiver\ → kernel event],
    node[game reads\ next frame],
    labels: ("A", "B", "C", "D"),
  ),
  caption: [The path of one press. A–D are measured or bounded below; the last
  step depends on the game's frame rate.],
)

#table(
  columns: (auto, 1fr, auto),
  table.header([Part], [How it is measured], [Result]),
  [A + B: phone], [Not measured. Requires a high-speed camera or on-device tracing.], [unknown],
  [C: network], [Half the WebSocket ping round-trip time logged by the receiver.], [emulator: 1.2 ms (RTT 2.4–2.5 ms)],
  [D: receiver], [`scripts/measure_latency.py`, below.], [median 0.32 ms],
  [Game], [At 60 frames per second, up to 16.7 ms until the next frame reads input.], [≤ 16.7 ms],
)

The emulator's network is virtual, inside the PC. Real Wi-Fi typically adds a
few milliseconds, with occasional spikes when the phone saves power, and must
be measured on your own phone and network.

== Measuring the receiver path

The script plays the phone's role from the same PC: it sends a press over
WebSocket, and waits for it on `/dev/input/eventN`. Kernel input events carry a
timestamp from the same wall clock as Python's `time.time()`, so the difference
is the time spent in the local TCP connection, the `websockets` library,
validation, `uinput` and the kernel:

#src("HEAD", "receiver/scripts/measure_latency.py")

Run it with the receiver running and no phone connected:

```sh
phocon-receiver &
python scripts/measure_latency.py --count 400
```

The author's result on EndeavourOS, kernel 6.18, Python 3.14:

```output
400 events, receiver path latency in ms:
  min 0.149  median 0.318  p95 0.408  max 0.548
```

The receiver is not where latency comes from: it adds about a third of a
millisecond.

== Measuring the network

When a phone disconnects, the receiver logs the last keepalive round trip:

```output
INFO client disconnected: ('127.0.0.1', 35126) (all buttons released)
INFO last network round-trip: 2.4 ms
```

For a reproducible network figure, connect the phone, play normally for one
minute, tap *Disconnect*, and record the value. Repeat five times and report
the median, because Wi-Fi round trips vary a lot from moment to moment.

== Code walkthrough

/ `find_gamepad`: Locates the device by name, exactly as a game would.
/ `wait_for_key`: Uses python-evdev's `async_read_loop`, so the script can wait
  for the event while sending the message in the same event loop.
/ `await asyncio.sleep(0)`: Lets the waiter task start reading _before_ the
  message is sent, so no event can be missed.
/ The 10 ms pause: keeps one measurement from queueing behind another.
/ The p95 (95th percentile): reported because averages hide occasional slow
  events, which is what players notice.
