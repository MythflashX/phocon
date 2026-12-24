// The Phocon wire protocol, phone side. Must match receiver/phocon_receiver/protocol.py.

import 'dart:convert';

/// Default TCP port of the Phocon receiver.
///
/// Must equal DEFAULT_PORT in receiver/phocon_receiver/server.py; a receiver
/// test reads this line and fails if the two drift apart.
const int defaultPort = 8770;

/// Protocol version this app speaks; the receiver announces its own in
/// "welcome". Version 2 added the hello handshake.
const int protocolVersion = 2;

/// WebSocket close codes the receiver uses to turn a phone away
/// (4000-4999 are reserved for applications by RFC 6455).
const int closeBusy = 4001;
const int closeUnauthorized = 4002;

/// The fourteen button names the receiver accepts.
const List<String> buttonNames = [
  'a', 'b', 'x', 'y', //
  'up', 'down', 'left', 'right',
  'start', 'select',
  'l1', 'r1', 'l2', 'r2',
];

/// The two stick names the receiver accepts.
const List<String> stickNames = ['left', 'right'];

/// Encodes the phone's first message: which protocol it speaks, and the
/// pairing code the receiver printed. Nothing else is accepted until this
/// has been sent and approved.
String helloMessage(String code) =>
    jsonEncode({'type': 'hello', 'protocol': protocolVersion, 'code': code});

/// Encodes one press (pressed = true) or release (pressed = false) message.
String buttonMessage(String name, bool pressed) {
  assert(buttonNames.contains(name), 'unknown button: $name');
  return jsonEncode({'type': 'button', 'name': name, 'pressed': pressed});
}

/// Encodes one stick position. [x] and [y] run from -1 to 1, positive being
/// right and down, and are rounded to two decimals: finer than a thumb can
/// aim, and short enough to keep the message small.
String stickMessage(String name, double x, double y) {
  assert(stickNames.contains(name), 'unknown stick: $name');
  return jsonEncode({
    'type': 'stick',
    'name': name,
    'x': _round(x),
    'y': _round(y),
  });
}

/// Rounds to two decimals and clamps into the range the receiver accepts.
num _round(double value) {
  final clamped = value.clamp(-1.0, 1.0);
  final rounded = (clamped * 100).round() / 100;
  // 1.0 encodes as "1.0"; whole numbers are sent as integers, which JSON
  // treats as the same value and which keeps the message shorter.
  return rounded == rounded.roundToDouble() ? rounded.toInt() : rounded;
}
