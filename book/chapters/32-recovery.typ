#import "../lib.typ": *

= Disconnects, Recovery and Malformed Input <ch-test-recovery>

A controller that works while everything goes right is half finished. This
chapter is a catalogue of everything that can go wrong between phone and
game, with the test that covers it and the result.

== Disconnect and recovery

#table(
  columns: (1.2fr, 1fr, 1.3fr),
  table.header([Situation], [Covered by], [Result]),
  [Phone disconnects politely], [`test_disconnect_releases_held_buttons`; emulator], [Held buttons released at once.],
  [App killed mid-press], [Emulator: `am force-stop` while holding A (debug and release builds)], [Released 0.25–0.32 s after the kill.],
  [Phone vanishes (no FIN, no close)], [`test_silent_client_is_dropped_by_ping_timeout`; emulator: app frozen with SIGSTOP], [Released 4.8 s after the freeze (design limit: 5 s).],
  [App sent to background], [Emulator: Home while holding Left], [Released 67 ms later; reconnects on return.],
  [Receiver stopped (SIGTERM / Ctrl+C) mid-press], [`test_sigterm_releases_held_buttons_and_exits_cleanly`], [Released; exit code 0.],
  [Receiver restarted], [Emulator; Dart test "lost connection: reconnect automatically"], [App reconnects within one retry delay.],
  [PC vanishes], [Dart `pingInterval`; not tested on hardware], [App should switch to *Reconnecting…* within a few seconds.],
  [Second phone], [`test_second_controller_is_refused…`; emulator], [Refused with 4001; the first phone is unaffected.],
  [Receiver crashes (`kill -9`) mid-press], [Manual: SDL 3 checker while A was held], [The kernel destroys the device with the process; SDL reported `a up`, then `GAMEPAD REMOVED`. Non-SDL programs may differ.],
)

== Malformed input and connection failures

#table(
  columns: (1.2fr, 1fr, 1.3fr),
  table.header([Input], [Covered by], [Result]),
  [Not JSON, not an object, wrong type], [`test_rejects_invalid_messages`], [`error` reply; connection stays open.],
  [Unknown button, wrong case, empty name], [same], [`error` reply: "unknown button name".],
  [`pressed` as 1, 0, `"true"`, `null`], [same], [`error` reply.],
  [Missing or extra fields], [same], [`error` reply.],
  [Binary frame], [`test_rejects_binary_frames`], [`error` reply.],
  [Frame over 256 bytes], [`test_oversized_frame_closes_connection_with_1009`], [Connection closed with 1009 before parsing.],
  [Hostile text in a field], [`test_error_text_does_not_echo_input`], [Never reflected back.],
  [Plain HTTP request (browser)], [manual, @ch-e2e], [`426 Upgrade Required`; logged and closed.],
  [Wrong address or port in the app], [Dart validation tests; emulator], [Clear message; app stays usable.],
  [Something else listening on the port], [`a server without a welcome…` (Dart)], ["did not identify as a Phocon receiver".],
  [Receiver of another protocol version], [`a different protocol version is refused` (Dart)], [Clear message naming both versions.],
)

== Try it yourself: a hostile client

Use the interactive client to feed the receiver garbage, and watch that the
gamepad never moves and the receiver never stops:

```sh
python -m websockets ws://127.0.0.1:8765
```

```output
> {"type": "button", "name": "rm -rf /", "pressed": true}
< {"type": "error", "message": "unknown button name"}
> {"type": "button", "name": "a", "pressed": true, "extra": 1}
< {"type": "error", "message": "button message needs exactly: type, name, pressed"}
> [1, 2, 3]
< {"type": "error", "message": "message must be a JSON object"}
```

None of this can do more than press one of eight gamepad buttons, because
every path to the kernel goes through `parse_message` and the `BUTTON_CODES`
allow-list.
