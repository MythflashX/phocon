// The Phocon wire protocol, phone side. Must match receiver/phocon_receiver/protocol.py.

import 'dart:convert';

/// Default TCP port of the Phocon receiver.
const int defaultPort = 8765;

/// Protocol version this app speaks; the receiver announces its own in "welcome".
const int protocolVersion = 1;

/// WebSocket close code the receiver uses when another phone is connected
/// (4000-4999 are reserved for applications by RFC 6455).
const int closeBusy = 4001;

/// The ten button names the receiver accepts.
const List<String> buttonNames = [
  'a', 'b', 'x', 'y', //
  'up', 'down', 'left', 'right',
  'start', 'select',
];

/// Encodes one press (pressed = true) or release (pressed = false) message.
String buttonMessage(String name, bool pressed) {
  assert(buttonNames.contains(name), 'unknown button: $name');
  return jsonEncode({'type': 'button', 'name': name, 'pressed': pressed});
}
