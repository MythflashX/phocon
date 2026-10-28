import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/widgets/dpad.dart';

const size = Size.square(180);

void main() {
  group('directionsAt', () {
    test('the centre is a dead zone', () {
      expect(directionsAt(const Offset(90, 90), size), isEmpty);
      expect(directionsAt(const Offset(100, 95), size), isEmpty);
    });

    test('straight directions', () {
      expect(directionsAt(const Offset(90, 10), size), {'up'});
      expect(directionsAt(const Offset(90, 170), size), {'down'});
      expect(directionsAt(const Offset(10, 90), size), {'left'});
      expect(directionsAt(const Offset(170, 90), size), {'right'});
    });

    test('diagonals press two directions', () {
      expect(directionsAt(const Offset(170, 10), size), {'up', 'right'});
      expect(directionsAt(const Offset(10, 170), size), {'down', 'left'});
    });

    test('sector borders sit at 22.5 degrees from each axis', () {
      // 20 degrees above "right" is still straight right; 25 degrees is diagonal.
      expect(directionsAt(const Offset(90 + 70, 90 - 25.5), size), {'right'});
      expect(directionsAt(const Offset(90 + 70, 90 - 32.6), size), {
        'up',
        'right',
      });
    });
  });

  group('DPad widget', () {
    late List<String> events;

    Future<Offset> pumpPad(WidgetTester tester) async {
      events = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: DPad(
              size: 180,
              onChanged: (d, pressed) => events.add('$d ${pressed ? 1 : 0}'),
            ),
          ),
        ),
      );
      return tester.getTopLeft(find.byType(DPad));
    }

    testWidgets('press and release one direction', (tester) async {
      final origin = await pumpPad(tester);
      final finger = await tester.startGesture(origin + const Offset(90, 10));
      await finger.up();
      expect(events, ['up 1', 'up 0']);
    });

    testWidgets('rolling the thumb from up through up-right to right', (
      tester,
    ) async {
      final origin = await pumpPad(tester);
      final finger = await tester.startGesture(origin + const Offset(90, 10));
      await finger.moveTo(origin + const Offset(170, 10));
      await finger.moveTo(origin + const Offset(170, 90));
      await finger.up();
      expect(events, ['up 1', 'right 1', 'up 0', 'right 0']);
    });

    testWidgets('jumping straight from up to down releases before pressing', (
      tester,
    ) async {
      final origin = await pumpPad(tester);
      final finger = await tester.startGesture(origin + const Offset(90, 10));
      await finger.moveTo(origin + const Offset(90, 170));
      await finger.cancel();
      expect(events, ['up 1', 'up 0', 'down 1', 'down 0']);
    });

    testWidgets('moving into the dead zone releases everything', (
      tester,
    ) async {
      final origin = await pumpPad(tester);
      final finger = await tester.startGesture(origin + const Offset(10, 90));
      await finger.moveTo(origin + const Offset(90, 90));
      expect(events, ['left 1', 'left 0']);
      await finger.up();
      expect(events, ['left 1', 'left 0']);
    });
  });
}
