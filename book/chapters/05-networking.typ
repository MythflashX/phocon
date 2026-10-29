#import "../lib.typ": *

= TCP, WebSockets and Local Networking <ch-network>

The phone and the PC are two computers on the same Wi-Fi network. This chapter
covers just enough networking to understand how a button press crosses that gap,
and what can go wrong on the way.

== Addresses and ports

Every device on your home network has a *private IP address*, usually in one of
these ranges: `192.168.x.x`, `10.x.x.x` or `172.16.x.x`–`172.31.x.x`. Your
router hands them out. Private addresses are not reachable from the internet, but
*every device on the same network can reach them*, including other people's
phones on a shared or café network.

A *port* is a number (1–65535) that identifies one program on a machine. The
Phocon receiver listens on TCP port *8765*, so the phone connects to
`PC-address:8765`.

Find your PC's address with:

```sh
ip -brief -4 address
# lo       UNKNOWN  127.0.0.1/8
# wlan0    UP       192.168.1.42/24      <- this is the address the phone needs
```

`127.0.0.1` (`localhost`) always means "this same machine". It is useful for
testing on the PC, but the phone must use the Wi-Fi address.

== Listening: `0.0.0.0` versus one address

A server _binds_ to an address to decide which network interfaces it accepts
connections on:

#table(
  columns: (auto, 1fr),
  table.header([Bind address], [Who can connect]),
  [`127.0.0.1`], [Only programs on the PC itself. Safe, but the phone cannot connect.],
  [`192.168.1.42`], [Anyone who can reach that one interface.],
  [`0.0.0.0`], [Anyone who can reach _any_ interface of the PC: Wi-Fi, Ethernet, VPN, Docker bridges.],
)

Phocon binds to `0.0.0.0` by default, so it works whatever your network
looks like. The `--host` option (@ch-reliability) restricts it to one address,
such as your Wi-Fi interface.

== TCP: a reliable, ordered byte stream

The receiver uses *TCP*. TCP gives two guarantees that matter for a controller:

- *Nothing is lost.* Lost packets are retransmitted automatically.
- *Order is preserved.* A release can never overtake the press it belongs to.

The price is that a lost packet delays everything behind it until it is
retransmitted ("head-of-line blocking"). On a healthy home Wi-Fi network this is
rare and short.

TCP also has *Nagle's algorithm*, which delays tiny writes so it can combine
them into fewer packets. That is bad for a controller, where each tiny message
should leave immediately. Python's `asyncio`, which the `websockets` library
runs on, turns Nagle off (`TCP_NODELAY`) for every TCP connection it creates.

== Why not raw TCP or UDP?

#table(
  columns: (auto, 1fr, 1fr),
  table.header([Transport], [Advantages], [Problems for Phocon]),
  [Raw TCP], [Simple, reliable, ordered.], [It is a _byte stream_: we would have to invent our own way to split it into messages.],
  [UDP], [No head-of-line blocking; lowest latency.], [Packets can be lost or reordered. A lost "release" means a stuck button, so we would have to rebuild reliability ourselves.],
  [*WebSocket*], [Reliable and ordered (it runs on TCP), carries whole messages, has built-in keep-alive (ping/pong), excellent libraries in Python and Dart.], [A small framing overhead (2–14 bytes per message).],
)

For buttons, which must never get stuck, reliability beats the last
millisecond of latency. Later analog sticks could reconsider UDP, because a lost
stick position is immediately replaced by the next one.

== How a WebSocket connection works

A WebSocket starts life as an ordinary HTTP request and then "upgrades":

```output
Phone → PC   GET / HTTP/1.1
             Host: 192.168.1.42:8765
             Upgrade: websocket
             Connection: Upgrade
             Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==
             Sec-WebSocket-Version: 13

PC → Phone   HTTP/1.1 101 Switching Protocols
             Upgrade: websocket
             Connection: Upgrade
             Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=
```

After the `101` response, both sides exchange *frames* over the same TCP
connection. Phocon only uses four kinds:

/ Text frames: carry our JSON messages.
/ Ping and pong: one side sends a ping and the other must answer with a pong.
  The `websockets` library sends a ping every 20 seconds by default and closes
  the connection if no pong arrives in time. This detects a phone that vanished
  without saying goodbye, for example when Wi-Fi drops. Phocon shortens these
  timings to a few seconds (@ch-reliability).
/ Close: a polite goodbye carrying a numeric code, such as `1000` (normal) or
  `1009` (message too big).

The URL scheme is `ws://` for plain WebSocket and `wss://` for WebSocket over TLS
(encrypted). Phocon uses `ws://`: the traffic is *not encrypted*.

== What the local network does not give you

#warn[Being "only on the local network" does not make a service secure. Any
device on the same Wi-Fi, such as a guest's phone, a smart TV or compromised IoT
device, can connect to the receiver and send button presses.]

In this edition Phocon has no pairing or authentication. The receiver
compensates by being harmless when abused: it validates every message and can
only press eight gamepad buttons. Do not run it on networks you do not trust.
@ch-security reviews the risks, and @ch-limits describes pairing as a future
improvement.

== Common network obstacles

/ Firewall: Arch-based systems ship with no firewall enabled, but if you use
  one you must allow the port, for example `sudo ufw allow 8765/tcp` or
  `sudo firewall-cmd --add-port=8765/tcp`.
/ Client isolation: Guest networks and some public Wi-Fi block devices from
  talking to each other. The phone then cannot reach the PC at all.
/ Different networks: A phone on mobile data, or on a separate 5 GHz "guest"
  SSID, is not on your LAN.
/ VPN: A VPN on the phone may route the connection away from your local network.
