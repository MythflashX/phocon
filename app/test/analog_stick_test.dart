import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/widgets/analog_stick.dart';

const size = Size.square(200);
const centre = Offset(100, 100);

/// Close to the rim, but inside the widget: a touch exactly on the edge is
/// outside the hit box and would never reach the stick.
const nearRim = Offset(90, 0);
final deflectionAtNearRim = stickVector(centre + nearRim, size).dx;

void main() {
  group('stickVector', () {
    test('the centre and the dead zone around it are exactly zero', () {
      expect(stickVector(centre, size), Offset.zero);
      expect(stickVector(centre + const Offset(10, 0), size), Offset.zero);
    });

    test('the rim is full deflection', () {
      final right = stickVector(centre + const Offset(100, 0), size);
      expect(right.dx, closeTo(1, 0.001));
      expect(right.dy, 0);
    });

    test('a thumb past the rim stays at full deflection', () {
      final beyond = stickVector(centre + const Offset(400, 0), size);
      expect(beyond.dx, closeTo(1, 0.001));
    });

    test('up is negative, as it is on the screen and in the kernel', () {
      expect(
        stickVector(centre - const Offset(0, 100), size).dy,
        closeTo(-1, 0.001),
      );
      expect(
        stickVector(centre + const Offset(0, 100), size).dy,
        closeTo(1, 0.001),
      );
    });

    test('deflection grows from zero at the edge of the dead zone', () {
      // Just outside a 0.15 dead zone on a 100 px radius.
      final small = stickVector(centre + const Offset(16, 0), size);
      expect(small.dx, greaterThan(0));
      expect(small.dx, lessThan(0.05));
      final half = stickVector(centre + const Offset(57.5, 0), size);
      expect(half.dx, closeTo(0.5, 0.01));
    });

    test('a diagonal keeps its direction and never exceeds full scale', () {
      final corner = stickVector(centre + const Offset(100, 100), size);
      expect(corner.distance, closeTo(1, 0.001));
      expect(corner.dx, closeTo(corner.dy, 0.001));
    });
  });

  group('AnalogStick', () {
    Future<List<Offset>> pumpStick(WidgetTester tester) async {
      final reports = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: AnalogStick(
              size: 200,
              onChanged: (x, y) => reports.add(Offset(x, y)),
            ),
          ),
        ),
      );
      return reports;
    }

    testWidgets('touching down reports at once, without waiting', (
      tester,
    ) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));

      await tester.startGesture(stick + nearRim);

      expect(reports, hasLength(1));
      expect(reports.single.dx, closeTo(deflectionAtNearRim, 0.01));
    });

    testWidgets('a dragging thumb is reported at most once per interval', (
      tester,
    ) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      final finger = await tester.startGesture(stick);
      reports.clear(); // the press itself is the centre, and says nothing

      // Five positions inside one 16 ms window: only the first goes out now.
      for (var i = 1; i <= 5; i++) {
        await finger.moveTo(stick + Offset(10.0 * i, 0));
      }
      expect(reports, hasLength(1));

      // When the window ends, the newest position goes out, not the queue.
      await tester.pump(const Duration(milliseconds: 16));
      expect(reports, hasLength(2));
      expect(
        reports.last.dx,
        closeTo(stickVector(centre + const Offset(50, 0), size).dx, 0.01),
      );

      await finger.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a thumb that stops moving stops reporting', (tester) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      final finger = await tester.startGesture(stick + const Offset(60, 0));
      reports.clear();

      for (var i = 0; i < 5; i++) {
        await finger.moveTo(stick + const Offset(60, 0)); // same place
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(reports, isEmpty);
      await finger.up();
      await tester.pumpAndSettle();
    });

    testWidgets('letting go centres the stick immediately', (tester) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      final finger = await tester.startGesture(stick + nearRim);
      reports.clear();

      await finger.up();

      expect(reports, [Offset.zero]);
      await tester.pumpAndSettle();
    });

    testWidgets('a cancelled touch centres the stick too', (tester) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      final finger = await tester.startGesture(stick + nearRim);
      reports.clear();

      await finger.cancel();

      expect(reports, [Offset.zero]);
      await tester.pumpAndSettle();
    });

    testWidgets('a second finger on the same pad is ignored', (tester) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      final first = await tester.startGesture(stick + nearRim, pointer: 1);
      reports.clear();

      final second = await tester.startGesture(stick - nearRim, pointer: 2);
      await second.up();

      expect(reports, isEmpty); // the owning finger still holds it right
      await first.up();
      expect(reports, [Offset.zero]);
      await tester.pumpAndSettle();
    });

    testWidgets('removing a deflected stick centres it', (tester) async {
      final reports = await pumpStick(tester);
      final stick = tester.getCenter(find.byType(AnalogStick));
      await tester.startGesture(stick + nearRim);
      reports.clear();

      await tester.pumpWidget(const SizedBox());

      expect(reports, [Offset.zero]);
    });
  });
}
