#import "../lib.typ": *

= Project Overview and Architecture <ch-overview>

Phocon has exactly two programs: an app on the phone and a receiver on the PC.
Everything else in this book is detail inside one of those two boxes or on the
wire between them.

== The whole system in one picture

#diagram(
  flow(
    node[*Phone*\ Flutter app\ (touch screen)],
    node[*Wi-Fi*\ WebSocket\ JSON messages],
    node[*PC*\ Python\ receiver],
    node[*Kernel*\ `uinput` →\ `/dev/input/eventN`],
    node[*Game*\ SDL / evdev],
    labels: ("send", "receive", "create & write", "read"),
  ),
  caption: [Phocon's data flow, left to right.],
)

Follow one button press through the picture:

+ Your thumb touches the *A* button on the phone screen.
+ The Flutter app notices the touch and sends a small text message over the
  network: "button `a` is now pressed".
+ The Python receiver on the PC reads that message, checks that it is valid,
  and tells the Linux kernel: "the virtual gamepad's `BTN_A` went down".
+ The kernel delivers that event through a device file in `/dev/input/`,
  exactly as it would for a USB gamepad.
+ The game, usually through the SDL library, reads the event and your character
  jumps.

Releasing the button sends a second message, "button `a` is now released", and
the same path repeats with the opposite value.

== Responsibilities of each component

#table(
  columns: (auto, 1fr, 1fr),
  table.header([Component], [Responsible for], [Not responsible for]),
  [Flutter app (phone)],
  [Drawing the controller; turning touches into press/release changes;
   keeping the connection open; showing connection state.],
  [Knowing anything about Linux input codes.],
  [Network (WebSocket)],
  [Delivering messages in order, without loss, while the connection lives.],
  [Security; it is not encrypted or authenticated in this edition.],
  [Python receiver (PC)],
  [Accepting connections; validating every message; tracking which buttons are
   held; creating the virtual gamepad; releasing everything on disconnect.],
  [Drawing anything; knowing which game is running.],
  [Linux kernel],
  [Making the virtual device look like real hardware to every program.],
  [Deciding what a button means in a game.],
)

The most important rule hides in the receiver row: *the receiver trusts nothing
it receives*. Any program on your network can open a connection to it, so every
message is validated before it can turn into an input event.

== Why these technologies

/ Python for the receiver: You already know it, and the `python-evdev` library
  gives direct access to Linux's input system. Its `asyncio` support lets one
  thread handle networking without blocking input.
/ WebSockets for transport: A WebSocket gives us a long-lived connection that
  carries discrete messages (not a raw byte stream) and works out of the box in
  both Python and Dart. @ch-network compares it with raw TCP and UDP.
/ `uinput` for output: It is the kernel's official way for a program to create
  an input device. @ch-uinput explains it.
/ Flutter for the phone: One Dart codebase builds for Android today and iOS
  later, and its touch-event API reports finger down and finger up precisely.

== Milestones

We build Phocon in milestones. Each milestone ends with a git tag, and each tag
is a working, tested program.

#table(
  columns: (auto, 1fr, auto),
  table.header([Tag], [What works at the end], [Chapters]),
  [`m1`], [A Python WebSocket server receives a test message.], [@ch-env, @ch-server],
  [`m2`], [Linux shows a "Phocon Virtual Gamepad" and we can press its buttons from Python.], [@ch-gamepad],
  [`m3`], [One button on the phone presses and releases a button on the PC.], [@ch-validation – @ch-first-button],
  [`m4`], [Full D-pad and A/B/X/Y layout.], [@ch-full-controller],
  [`m5`], [One controller at a time, fast drop detection, reconnection, clean shutdown.], [@ch-reliability, @ch-app-reliability],
  [`m6`], [Latency measurement and the SDL2 check tool.], [@ch-latency, @ch-e2e],
)

== The finished repository

```output
phocon/
├── receiver/                 Python receiver (runs on the PC)
│   ├── phocon_receiver/      the Python package
│   ├── tests/                automated tests (pytest)
│   ├── scripts/              demo and latency measurement
│   ├── udev/                 permission rule for /dev/uinput
│   ├── pyproject.toml        package metadata
│   └── requirements*.txt     pinned dependencies
├── app/                      Flutter app (runs on the phone)
├── tools/                    diagnostic programs (SDL 3 and SDL 2 checks)
├── book/                     the source of this book
└── README.md, LICENSE        how to install and run; MIT licence
```

@ch-structure describes every file in detail.
