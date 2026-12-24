import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/main.dart';
import 'package:phocon/widgets/dpad.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('landscape screen shows the D-pad, face buttons and menu keys', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'host': '10.0.0.7'});

    await tester.pumpWidget(const PhoconApp());

    expect(find.byType(DPad), findsOneWidget);
    for (final label in ['A', 'B', 'X', 'Y', 'START', 'SELECT']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Disconnected'), findsOneWidget);
    await tester.pump();
    expect(find.text('10.0.0.7'), findsOneWidget); // last address restored
    expect(tester.takeException(), isNull); // no layout overflow
  });
}
