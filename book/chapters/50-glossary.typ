#import "../lib.typ": *

#set heading(numbering: none)
= Glossary

== Linux and input

/ `ABS_*`: Event codes for absolute axes, such as stick positions and hats.
/ ACL: Access control list; extra per-user file permissions, shown as `+` in
  `ls -l`.
/ `BTN_*`: Event codes for buttons. `BTN_A` = `BTN_SOUTH` = `BTN_GAMEPAD` = 304.
/ Capabilities: The event types and codes a device declares it can produce.
/ evdev: The kernel's generic input event interface, exposed as
  `/dev/input/eventN`; also the name of the Python library python-evdev.
/ `EV_KEY`, `EV_SYN`: Event types for keys/buttons, and for frame boundaries.
/ Frame: A group of events ended by `SYN_REPORT`; readers apply it as a whole.
/ `input_event`: The fixed-size record read from an event file: time, type,
  code, value.
/ Kernel module: A piece of the kernel loaded on demand, such as `uinput`.
/ SDL: Simple DirectMedia Layer, the library most games use for input. SDL's
  gamepad API presents every controller with standard button names.
/ SIGINT, SIGTERM, SIGKILL: Signals that ask a process to stop. Ctrl+C sends
  SIGINT; `kill` sends SIGTERM; `kill -9` sends SIGKILL, which cannot be
  handled.
/ udev: The service that creates device files and attaches properties such as
  `ID_INPUT_JOYSTICK` and permissions such as `uaccess`.
/ `uaccess`: A udev tag: logind grants the device to the user logged in at the
  local seat.
/ uinput: The kernel module that lets a program create input devices.

== Networking

/ `0.0.0.0`: Bind address meaning "all interfaces of this machine".
/ Close code: A number in a WebSocket close frame: 1000 normal, 1001 going
  away, 1009 message too big, 4000–4999 application-defined (Phocon: 4001 busy).
/ Handshake: The HTTP request and `101 Switching Protocols` response that
  start a WebSocket.
/ Head-of-line blocking: In TCP, a lost packet delays everything behind it.
/ Nagle's algorithm: TCP's batching of small writes; disabled with
  `TCP_NODELAY`.
/ Ping/pong: WebSocket keep-alive frames used to detect dead peers.
/ Port: A number identifying one program on a machine; Phocon uses 8765.
/ Private address: An address such as `192.168.x.x` used inside a local
  network.
/ RTT: Round-trip time: there and back again.
/ TCP: Reliable, ordered byte-stream transport.
/ UDP: Unreliable, unordered datagram transport.
/ WebSocket: A message-based, two-way protocol on top of TCP, started by an
  HTTP upgrade.

== Python

/ asyncio: Python's library for cooperative concurrency with an event loop.
/ Closure: An inner function that remembers variables of its enclosing
  function (`make_handler`).
/ Coroutine: A function defined with `async def`; it runs when awaited.
/ Dataclass: A class whose fields generate `__init__`, `__eq__`, etc.
/ Editable install: `pip install -e .`, importing the package from your source
  folder.
/ Monkeypatch: Replacing an attribute during a test (pytest fixture).
/ Virtual environment: A private set of installed packages for one project.

== Flutter and Dart

/ `ChangeNotifier`: An observable object; widgets rebuild when it notifies.
/ FVM: Flutter Version Management; pins the Flutter SDK per project.
/ Future, Stream: Dart's single async value, and sequence of async values.
/ `Listener`: The widget that reports raw pointer events.
/ Null safety: Dart's guarantee that a non-`?` type is never `null`.
/ Pointer: One finger, mouse or stylus contact, with a unique id.
/ `pubspec.yaml`: The Dart project file listing name, version and
  dependencies.
/ Widget, State: An immutable UI description, and the object holding changing
  data for a `StatefulWidget`.

== Gamepad

/ Action buttons: The face buttons A, B, X, Y.
/ D-pad: Directional pad: four digital directions, often with diagonals.
/ Dead zone: An area where input is ignored to prevent jitter, such as the
  centre of Phocon's D-pad.
/ Hat: An axis pair reporting a D-pad as −1, 0 or 1 per axis.
/ Mapping: SDL's translation from a device's raw buttons to standard names.
