import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/main.dart';
import 'package:phocon/widgets/dpad.dart';

void main() {
  testWidgets('landscape screen shows the D-pad and all four face buttons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const PhoconApp());

    expect(find.byType(DPad), findsOneWidget);
    for (final label in ['A', 'B', 'X', 'Y']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Disconnected'), findsOneWidget);
    expect(tester.takeException(), isNull); // no layout overflow
  });
}
