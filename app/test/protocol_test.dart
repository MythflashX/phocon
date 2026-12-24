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

  test('the phone knows the same fourteen buttons as the receiver', () {
    expect(buttonNames, [
      'a', 'b', 'x', 'y', //
      'up', 'down', 'left', 'right',
      'start', 'select',
      'l1', 'r1', 'l2', 'r2',
    ]);
  });

  test('stick messages match the receiver protocol exactly', () {
    expect(jsonDecode(stickMessage('left', 0.5, -0.25)), {
      'type': 'stick',
      'name': 'left',
      'x': 0.5,
      'y': -0.25,
    });
  });

  test('positions are rounded to two decimals', () {
    expect(jsonDecode(stickMessage('right', 0.123456, -0.987654)), {
      'type': 'stick',
      'name': 'right',
      'x': 0.12,
      'y': -0.99,
    });
  });

  test('positions outside the range are clamped, never rejected', () {
    // The receiver refuses anything beyond 1, so the phone must not send it.
    expect(jsonDecode(stickMessage('left', 1.5, -4)), {
      'type': 'stick',
      'name': 'left',
      'x': 1,
      'y': -1,
    });
  });

  test('a stick message fits inside the receiver size limit', () {
    // MAX_MESSAGE_BYTES in receiver/phocon_receiver/protocol.py.
    expect(
      utf8.encode(stickMessage('right', -0.99, -0.99)).length,
      lessThan(256),
    );
  });

  test('the phone knows the same two sticks as the receiver', () {
    expect(stickNames, ['left', 'right']);
  });
}
