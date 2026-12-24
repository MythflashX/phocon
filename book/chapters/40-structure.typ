#import "../lib.typ": *

= How the Project Fits Together <ch-structure>

This chapter is the map you will come back to when changing Phocon months from
now: where everything lives, which file talks to which, and the two tables that
both programs must agree on.

== Directory structure

```output
phocon/
├── README.md, LICENSE, THIRD_PARTY_LICENSES.md
├── receiver/                         Python, runs on the PC
│   ├── phocon_receiver/
│   │   ├── __main__.py               python -m phocon_receiver
│   │   ├── server.py                 networking, lifecycle, command line
│   │   ├── protocol.py               message validation and replies
│   │   └── gamepad.py                uinput device and button map
│   ├── tests/                        54 pytest tests
│   ├── scripts/                      press_demo.py, measure_latency.py
│   ├── udev/60-phocon-uinput.rules   permission rule for /dev/uinput
│   ├── pyproject.toml                package, entry point, ruff settings
│   └── requirements.txt, requirements-dev.txt
├── app/                              Flutter, runs on the phone
│   ├── lib/
│   │   ├── main.dart                 app, controller screen, connection bar
│   │   ├── connection.dart           WebSocket, states, reconnection
│   │   ├── protocol.dart             message format, constants
│   │   └── widgets/                  game_button, dpad, face_buttons
│   ├── test/                         26 Flutter tests
│   ├── android/, ios/                native host projects
│   ├── pubspec.yaml, pubspec.lock    dependencies
│   └── .fvmrc                        Flutter version (3.47.6)
├── tools/                            SDL 3 (C) and SDL 2 (Python) checkers
└── book/                             this book (Typst) and build.py
```

== How the files interact

#diagram(
  flow(
    node[`widgets/*`\ touch → (name, pressed)],
    node[`main.dart`\ `_send`],
    node[`connection.dart`\ `sendButton`],
    node[`protocol.dart`\ JSON],
    labels: ("onChanged", "", "encode"),
  ),
  caption: [Phone side.],
)

#diagram(
  flow(
    node[`server.py`\ `handle_client`],
    node[`protocol.py`\ `parse_message`],
    node[`gamepad.py`\ `set_button`],
    node[kernel\ `/dev/input/eventN`],
    labels: ("raw text", "ButtonMessage", "EV_KEY + SYN"),
  ),
  caption: [PC side.],
)

#table(
  columns: (auto, 1fr, auto),
  table.header([File], [Owns], [Imports from]),
  [`gamepad.py`], [The uinput device, the button map, the held set], [python-evdev],
  [`protocol.py`], [What a valid message is; welcome and error texts], [`gamepad.py` (names, device name)],
  [`server.py`], [Connections, the one-controller rule, timeouts, signals, CLI], [`protocol.py`, `gamepad.py`, websockets],
  [`protocol.dart`], [Message encoding, protocol version, close code, port], [—],
  [`connection.dart`], [Socket, state machine, retries, validation of the address], [`protocol.dart`],
  [`game_button.dart`, `dpad.dart`], [Turning touches into (name, pressed) changes], [—],
  [`main.dart`], [Screen layout, lifecycle, saved address, haptics], [all of the above],
)

== The two shared tables

These values are duplicated in Python and Dart, and must stay identical.

#table(
  columns: (auto, auto, auto),
  table.header([Concept], [Python (receiver)], [Dart (app)]),
  [Button names], [`BUTTON_CODES` keys, `gamepad.py`], [`buttonNames`, `protocol.dart`],
  [Protocol version], [`PROTOCOL_VERSION = 2`], [`protocolVersion = 2`],
  [Default port], [`DEFAULT_PORT = 8770`], [`defaultPort = 8770`],
  [Busy close code], [`CLOSE_BUSY = 4001`], [`closeBusy = 4001`],
  [Message size limit], [`MAX_MESSAGE_BYTES = 256`], [(messages are ~50 bytes)],
)

Duplication that must stay identical is duplication worth a test. The port
has one: `test_default_port_matches_the_app` reads `defaultPort` out of
`protocol.dart` and compares it to `DEFAULT_PORT`, so changing one side
alone fails the receiver suite rather than quietly stranding a first-time
user on a port nothing is listening to.

The port was *8765* until after milestone 13, which is the number the logs
in the earlier chapters show. It moved to 8770 because 8765 is a popular
choice and was already taken on one of the machines Phocon runs on — the
kind of collision worth avoiding by default rather than explaining in
troubleshooting. Nothing about the protocol depends on the number, and
`--port` has always been there.

== Controller mapping, end to end

#table(
  columns: (auto, auto, auto, auto, auto),
  table.header([Phone], [Protocol name], [Linux code], [Number], [SDL button]),
  [A (green, bottom)], [`a`], [`BTN_A`], [304], [`a`],
  [B (red, right)], [`b`], [`BTN_B`], [305], [`b`],
  [X (blue, left)], [`x`], [`BTN_X`], [307], [`x`],
  [Y (yellow, top)], [`y`], [`BTN_Y`], [308], [`y`],
  [D-pad up], [`up`], [`BTN_DPAD_UP`], [544], [`dpup`],
  [D-pad down], [`down`], [`BTN_DPAD_DOWN`], [545], [`dpdown`],
  [D-pad left], [`left`], [`BTN_DPAD_LEFT`], [546], [`dpleft`],
  [D-pad right], [`right`], [`BTN_DPAD_RIGHT`], [547], [`dpright`],
)

== Adding a button: a worked plan

Say you want *Start*. The tables above tell you every place to touch:

+ `gamepad.py`: add `"start": ecodes.BTN_START` to `BUTTON_CODES`. The
  allow-list and the device's capabilities both follow automatically.
+ `protocol.dart`: add `'start'` to `buttonNames`.
+ Both test suites: add the name where they list all buttons.
+ `main.dart`: place a `GameButton` whose `onChanged` calls
  `_send('start', pressed)`.
+ @ch-protocol: document the new name. The protocol version does not change,
  because old phones remain valid; a receiver without the button would reject
  the new name with an error, not misbehave.
+ Restart the receiver: capabilities are fixed when the device is created
  (@ch-uinput), and games may need restarting to notice the new button.
