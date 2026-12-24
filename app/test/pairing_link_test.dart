// Milestone 14: reading what the receiver's QR code says.

import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/pairing_link.dart';
import 'package:phocon/protocol.dart';

void main() {
  test('a full link gives address, port and code', () {
    expect(
      parsePairingLink('phocon://192.168.1.42:8765?code=636512'),
      const PairingLink(host: '192.168.1.42', port: 8765, code: '636512'),
    );
  });

  test('a link from a receiver without pairing leaves the code empty', () {
    expect(
      parsePairingLink('phocon://10.0.0.5:9000'),
      const PairingLink(host: '10.0.0.5', port: 9000, code: ''),
    );
  });

  test('a link with no port means the default port', () {
    expect(parsePairingLink('phocon://10.0.0.5')?.port, defaultPort);
  });

  test('surrounding whitespace from the scanner is ignored', () {
    expect(parsePairingLink('  phocon://10.0.0.5:9000\n')?.host, '10.0.0.5');
  });

  group('refuses anything that is not a Phocon link', () {
    final rubbish = {
      'another app': 'https://example.com/?code=636512',
      'a Wi-Fi QR code': 'WIFI:T:WPA;S:kitchen;P:hunter2;;',
      'plain text': 'hello',
      'empty': '',
      'no host': 'phocon://',
      'an impossible port': 'phocon://10.0.0.5:99999',
      'a code that is not six digits': 'phocon://10.0.0.5:9000?code=12',
      'a code with letters': 'phocon://10.0.0.5:9000?code=abcdef',
    };
    rubbish.forEach((what, text) {
      test(what, () => expect(parsePairingLink(text), isNull));
    });
  });
}
