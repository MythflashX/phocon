import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/main.dart';
import 'package:phocon/widgets/analog_stick.dart';
import 'package:phocon/widgets/connection_panel.dart';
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
    await tester.pump();

    expect(find.byType(DPad), findsOneWidget);
    expect(find.byType(AnalogStick), findsNWidgets(2));
    for (final label in [
      'A',
      'B',
      'X',
      'Y',
      'START',
      'SELECT',
      'L1',
      'L2',
      'R1',
      'R2',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    // A known PC: the controller is whole, with only the status pill over it.
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.byType(ConnectionPanel), findsNothing);
    expect(tester.takeException(), isNull); // no layout overflow
  });

  testWidgets('the pill opens the panel, with the last PC remembered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'host': '10.0.0.7',
      'port': 8765,
      'code': '246810',
    });

    await tester.pumpWidget(const PhoconApp());
    await tester.pump();
    await tester.tap(find.byKey(const Key('connection-pill')));
    await tester.pump();

    expect(find.text('10.0.0.7'), findsOneWidget); // last address restored
    expect(find.text('246810'), findsOneWidget); // and the pairing code
    expect(find.text('CONNECT'), findsOneWidget);

    await tester.tap(find.byKey(const Key('close')));
    await tester.pump();
    expect(find.byType(ConnectionPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a first run asks for the PC without being asked', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const PhoconApp());
    await tester.pump();

    // Nothing saved: the panel shows itself, because an empty address is the
    // one thing the player cannot fix by pressing buttons.
    expect(find.byType(ConnectionPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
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
      expect(find.text('L2'), findsOneWidget, reason: '$screen');
      expect(find.text('R2'), findsOneWidget, reason: '$screen');
      // The panel opens itself here (nothing is saved), so this also checks
      // that it fits on the smallest screen.
      expect(find.byType(ConnectionPanel), findsOneWidget, reason: '$screen');
      // A RenderFlex overflow is reported as an exception, not a failure.
      expect(tester.takeException(), isNull, reason: 'overflow at $screen');
    }
  });
}
