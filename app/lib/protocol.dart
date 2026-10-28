// The Phocon wire protocol, phone side. Must match receiver/phocon_receiver/protocol.py.

import 'dart:convert';

/// Default TCP port of the Phocon receiver.
const int defaultPort = 8765;

/// The eight button names the receiver accepts.
const List<String> buttonNames = [
  'a', 'b', 'x', 'y', //
  'up', 'down', 'left', 'right',
];

/// Encodes one press (pressed = true) or release (pressed = false) message.
String buttonMessage(String name, bool pressed) {
  assert(buttonNames.contains(name), 'unknown button: $name');
  return jsonEncode({'type': 'button', 'name': name, 'pressed': pressed});
}
