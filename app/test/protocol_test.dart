import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/protocol.dart';

void main() {
  test('button messages match the receiver protocol exactly', () {
    expect(jsonDecode(buttonMessage('a', true)), {
      'type': 'button',
      'name': 'a',
      'pressed': true,
    });
    expect(jsonDecode(buttonMessage('left', false)), {
      'type': 'button',
      'name': 'left',
      'pressed': false,
    });
  });

  test('the phone knows the same ten buttons as the receiver', () {
    expect(buttonNames, [
      'a', 'b', 'x', 'y', //
      'up', 'down', 'left', 'right',
      'start', 'select',
    ]);
  });
}
