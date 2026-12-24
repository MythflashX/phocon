// Milestone 13 and 14: the player badge, and the scan button.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/connection.dart';
import 'package:phocon/widgets/connection_panel.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('the pill', () {
    testWidgets('shows which gamepad the PC gave this phone', (tester) async {
      await tester.pumpWidget(
        _wrap(
          ConnectionPill(
            status: ConnectionStatus.connected,
            host: '192.168.1.42',
            player: 2,
            onTap: () {},
          ),
        ),
      );
      expect(find.text('P2'), findsOneWidget);
      expect(find.text('192.168.1.42'), findsOneWidget);
    });

    testWidgets('shows no badge while offline', (tester) async {
      await tester.pumpWidget(
        _wrap(
          ConnectionPill(
            status: ConnectionStatus.disconnected,
            host: '192.168.1.42',
            player: 2, // stale, and must not be shown
            onTap: () {},
          ),
        ),
      );
      expect(find.byKey(const Key('player')), findsNothing);
      expect(find.text('OFFLINE'), findsOneWidget);
    });
  });

  group('the panel', () {
    ConnectionPanel panel({VoidCallback? onScan, bool connected = false}) =>
        ConnectionPanel(
          host: TextEditingController(text: '192.168.1.42'),
          port: TextEditingController(text: '8765'),
          code: TextEditingController(),
          status: connected
              ? ConnectionStatus.connected
              : ConnectionStatus.disconnected,
          error: null,
          onConnect: () {},
          onClose: () {},
          onScan: onScan,
        );

    testWidgets('offers scanning, and reports the tap', (tester) async {
      var scans = 0;
      await tester.pumpWidget(_wrap(panel(onScan: () => scans++)));
      await tester.tap(find.byKey(const Key('scan')));
      expect(scans, 1);
    });

    testWidgets('has no scan button where there is no camera', (tester) async {
      await tester.pumpWidget(_wrap(panel()));
      expect(find.byKey(const Key('scan')), findsNothing);
      expect(find.byKey(const Key('connect')), findsOneWidget);
    });

    testWidgets('does not scan over a live connection', (tester) async {
      var scans = 0;
      await tester.pumpWidget(
        _wrap(panel(onScan: () => scans++, connected: true)),
      );
      await tester.tap(find.byKey(const Key('scan')));
      expect(scans, 0); // the fields are locked while connected
    });
  });
}
