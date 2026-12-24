import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/main.dart';
import 'package:phocon/widgets/analog_stick.dart';
import 'package:phocon/widgets/dpad.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('landscape screen shows the D-pad, face buttons and menu keys', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'host': '10.0.0.7',
      'code': '246810',
    });

    await tester.pumpWidget(const PhoconApp());

    expect(find.byType(DPad), findsOneWidget);
    expect(find.byType(AnalogStick), findsNWidgets(2));
    for (final label in ['A', 'B', 'X', 'Y', 'START', 'SELECT']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Disconnected'), findsOneWidget);
    await tester.pump();
    expect(find.text('10.0.0.7'), findsOneWidget); // last address restored
    expect(find.text('246810'), findsOneWidget); // and the pairing code
    expect(tester.takeException(), isNull); // no layout overflow
  });

  testWidgets('every control fits, from a small phone to a tablet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.reset);

    // Landscape sizes in physical pixels: a small budget phone, a tall
    // modern phone, and a tablet.
    const screens = [Size(1280, 720), Size(2340, 1080), Size(2560, 1600)];
    for (final screen in screens) {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(const PhoconApp());
      await tester.pump();

      expect(find.byType(DPad), findsOneWidget, reason: '$screen');
      expect(find.byType(AnalogStick), findsNWidgets(2), reason: '$screen');
      expect(find.text('START'), findsOneWidget, reason: '$screen');
      // A RenderFlex overflow is reported as an exception, not a failure.
      expect(tester.takeException(), isNull, reason: 'overflow at $screen');
    }
  });
}
