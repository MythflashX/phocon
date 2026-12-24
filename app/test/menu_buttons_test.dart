import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/widgets/menu_buttons.dart';

void main() {
  Future<List<(String, bool)>> pumpMenu(WidgetTester tester) async {
    final changes = <(String, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: MenuButtons(
            size: 120,
            onChanged: (name, pressed) => changes.add((name, pressed)),
          ),
        ),
      ),
    );
    return changes;
  }

  testWidgets('each capsule reports its own name', (tester) async {
    final changes = await pumpMenu(tester);

    final start = await tester.startGesture(
      tester.getCenter(find.text('START')),
    );
    await start.up();
    final select = await tester.startGesture(
      tester.getCenter(find.text('SELECT')),
    );
    await select.up();

    expect(changes, [
      ('start', true),
      ('start', false),
      ('select', true),
      ('select', false),
    ]);
  });

  testWidgets('the capsules are wider than they are tall', (tester) async {
    await pumpMenu(tester);
    final size = tester.getSize(
      find.ancestor(of: find.text('START'), matching: find.byType(Container)),
    );
    expect(size.width, greaterThan(size.height));
  });
}
