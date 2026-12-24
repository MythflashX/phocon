import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/widgets/shoulder_buttons.dart';

void main() {
  Future<void> pump(WidgetTester tester, String side, List<String> log) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ShoulderButtons(
                side: side,
                size: 160,
                onChanged: (name, pressed) =>
                    log.add('$name ${pressed ? 'down' : 'up'}'),
              ),
            ),
          ),
        ),
      );

  testWidgets('the left pair is the trigger over the bumper', (tester) async {
    final log = <String>[];
    await pump(tester, 'l', log);

    expect(find.text('L2'), findsOneWidget);
    expect(find.text('L1'), findsOneWidget);
    // The trigger is the one further from the palm, so it sits above.
    final trigger = tester.getCenter(find.text('L2'));
    final bumper = tester.getCenter(find.text('L1'));
    expect(trigger.dy, lessThan(bumper.dy));
  });

  testWidgets('the right pair reports its own names', (tester) async {
    final log = <String>[];
    await pump(tester, 'r', log);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('R1')),
    );
    await tester.pump();
    expect(log, ['r1 down']);
    await gesture.up();
    await tester.pump();
    expect(log, ['r1 down', 'r1 up']);
  });

  testWidgets('a pill is wider than it is tall', (tester) async {
    await pump(tester, 'l', <String>[]);
    final size = tester.getSize(
      find
          .ancestor(of: find.text('L1'), matching: find.byType(Container))
          .first,
    );
    expect(size.width, greaterThan(size.height));
  });
}
