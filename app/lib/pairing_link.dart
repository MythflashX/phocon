// Milestone 14: the pairing link the receiver draws as a QR code.
//
// Must match receiver/phocon_receiver/link.py. One URL carries everything
// the phone needs:
//
//     phocon://192.168.1.42:8770?code=636512
//
// The code is missing when the receiver runs with --no-pairing, and then the
// app must send an empty code rather than invent one.

import 'connection.dart';
import 'protocol.dart';

/// What a scanned Phocon QR code says.
class PairingLink {
  const PairingLink({required this.host, required this.port, this.code = ''});

  final String host;
  final int port;
  final String code;

  @override
  String toString() => 'PairingLink($host:$port, code: "$code")';

  @override
  bool operator ==(Object other) =>
      other is PairingLink &&
      other.host == host &&
      other.port == port &&
      other.code == code;

  @override
  int get hashCode => Object.hash(host, port, code);
}

/// The scheme of a Phocon pairing link. Deliberately not http: nothing should
/// ever try to open one in a browser.
const String pairingScheme = 'phocon';

/// Reads a scanned string, or returns null if it is not a Phocon link.
///
/// A camera points at whatever is in front of it, so most of what this sees
/// will be a Wi-Fi code, a packet label or someone's business card. Anything
/// it cannot use with confidence is refused rather than half-applied: the
/// address and code reaching the connection must be ones a receiver printed.
PairingLink? parsePairingLink(String scanned) {
  final Uri uri;
  try {
    uri = Uri.parse(scanned.trim());
  } on FormatException {
    return null;
  }
  if (uri.scheme != pairingScheme) return null;
  final host = uri.host;
  final port = uri.hasPort ? uri.port : defaultPort;
  // The same checks the typed-in fields get: a QR code is just a faster way
  // of filling them, not a way around them.
  if (validateAddress(host, port) != null) return null;
  final code = uri.queryParameters['code'] ?? '';
  if (validateCode(code) != null) return null;
  return PairingLink(host: host, port: port, code: code);
}
