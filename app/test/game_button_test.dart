import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/widgets/game_button.dart';

Future<List<bool>> pumpButton(WidgetTester tester) async {
  final changes = <bool>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: GameButton(label: 'A', onChanged: changes.add),
      ),
    ),
  );
  return changes;
}

void main() {
  testWidgets('press on finger down, release on finger up', (tester) async {
    final changes = await pumpButton(tester);
    final finger = await tester.startGesture(tester.getCenter(find.text('A')));
    expect(changes, [true]);
    await finger.up();
    expect(changes, [true, false]);
  });

  testWidgets('a cancelled touch counts as a release', (tester) async {
    final changes = await pumpButton(tester);
    final finger = await tester.startGesture(tester.getCenter(find.text('A')));
    await finger.cancel();
    expect(changes, [true, false]);
  });

  testWidgets('two fingers: release only when the last one lifts', (
    tester,
  ) async {
    final changes = await pumpButton(tester);
    final center = tester.getCenter(find.text('A'));
    final first = await tester.startGesture(center, pointer: 1);
    final second = await tester.startGesture(center, pointer: 2);
    expect(changes, [true]);
    await first.up();
    expect(changes, [true]);
    await second.up();
    expect(changes, [true, false]);
  });

  testWidgets('removing a held button releases it', (tester) async {
    final changes = await pumpButton(tester);
    await tester.startGesture(tester.getCenter(find.text('A')));
    await tester.pumpWidget(const SizedBox());
    expect(changes, [true, false]);
  });
}
