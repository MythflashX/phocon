// Milestone 14: editing the layout on the real screen.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/layout.dart';
import 'package:phocon/main.dart';
import 'package:phocon/profiles.dart';
import 'package:phocon/widgets/analog_stick.dart';
import 'package:phocon/widgets/dpad.dart';
import 'package:phocon/widgets/layout_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A landscape phone with a PC already known, so the panel stays shut.
Future<void> startApp(WidgetTester tester, {Map<String, Object>? prefs}) async {
  tester.view.physicalSize = const Size(2340, 1080);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  // Without this the instance cached by an earlier test is handed back and
  // the values seeded below are never read — tests then pass alone and
  // fail together, which is the worst way for them to fail.
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues({
    'host': '10.0.0.7',
    'code': '246810',
    ...?prefs,
  });
  await tester.pumpWidget(const PhoconApp());
  await tester.pump();
}

Future<void> openEditor(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('connection-pill')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('edit-layout')));
  await tester.pump();
}

/// One saved profile holding [layout], as the app stores it.
String onlyProfile(PadLayout layout) =>
    LayoutProfiles.initial.replacing(layout).encode();

/// The active layout as it has been written to storage.
Future<PadLayout> saved() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return LayoutProfiles.decode(prefs.getString('profiles')).layout;
}

void main() {
  testWidgets('the editor opens from the panel and closes with DONE', (
    tester,
  ) async {
    await startApp(tester);
    expect(find.byType(EditableControl), findsNothing);

    await openEditor(tester);
    // One frame for the outlines, one for the bar.
    expect(
      find.byType(EditableControl),
      findsNWidgets(ControlId.values.length),
    );
    expect(find.text('DRAG TO MOVE · PINCH TO RESIZE'), findsOneWidget);
    expect(find.text('PHOCON'), findsNothing); // the wordmark steps aside

    await tester.tap(find.byKey(const Key('done-layout')));
    await tester.pump();
    expect(find.byType(EditableControl), findsNothing);
    expect(find.byType(DPad), findsOneWidget); // and the pad is back
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a control moves it and saves where it went', (
    tester,
  ) async {
    await startApp(tester);
    await openEditor(tester);

    final before = tester.getCenter(find.byKey(const Key('edit-dpad')));
    await tester.drag(
      find.byKey(const Key('edit-dpad')),
      const Offset(120, -90),
    );
    await tester.pumpAndSettle();
    final after = tester.getCenter(find.byKey(const Key('edit-dpad')));

    expect(after.dx, greaterThan(before.dx));
    expect(after.dy, lessThan(before.dy));

    final stored = await saved();
    expect(stored[ControlId.dpad], isNot(PadLayout.defaults[ControlId.dpad]));
    expect(
      stored[ControlId.dpad].x,
      greaterThan(PadLayout.defaults[ControlId.dpad].x),
    );
    expect(
      stored[ControlId.dpad].y,
      lessThan(PadLayout.defaults[ControlId.dpad].y),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a control dragged hard at the wall stops at the edge', (
    tester,
  ) async {
    await startApp(tester);
    await openEditor(tester);

    await tester.drag(
      find.byKey(const Key('edit-menu')),
      const Offset(4000, 4000),
    );
    await tester.pumpAndSettle();

    final stored = await saved();
    expect(stored[ControlId.menu], const ControlPlacement(1, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the control underneath never sees the gesture', (tester) async {
    // A drag over the D-pad's up arrow must move the D-pad, not walk a
    // character across the room. Checked on the wrapper directly, with a
    // child that would record a touch if one reached it.
    var touches = 0;
    var moves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: EditableControl(
                id: ControlId.dpad,
                placement: const ControlPlacement(0, 0),
                area: const Size(400, 400),
                onChanged: (_) => moves++,
                child: GestureDetector(
                  onTap: () => touches++,
                  onPanUpdate: (_) => touches++,
                  child: Container(color: Colors.blue),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('edit-dpad')));
    await tester.drag(find.byKey(const Key('edit-dpad')), const Offset(30, 30));
    await tester.pumpAndSettle();

    expect(touches, 0); // nothing got through
    expect(moves, greaterThan(0)); // but the drag was felt
  });

  testWidgets('RESET puts everything back, and is dead until something moves', (
    tester,
  ) async {
    await startApp(tester);
    await openEditor(tester);

    // Nothing has moved yet, so RESET does nothing when tapped.
    await tester.tap(find.byKey(const Key('reset-layout')));
    await tester.pumpAndSettle();
    expect((await saved()).isDefault, isTrue);

    await tester.drag(find.byKey(const Key('edit-dpad')), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect((await saved()).isDefault, isFalse);

    await tester.tap(find.byKey(const Key('reset-layout')));
    await tester.pumpAndSettle();
    expect((await saved()).isDefault, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved layout is used on the next start', (tester) async {
    await startApp(
      tester,
      prefs: {
        'profiles': onlyProfile(
          PadLayout.defaults.with_(
            ControlId.dpad,
            const ControlPlacement(0.9, -0.9, 1.4),
          ),
        ),
      },
    );

    // The D-pad is drawn where the saved layout says, not where the
    // defaults do: top right rather than bottom left.
    final screen = tester.getSize(find.byType(MaterialApp));
    final dpad = tester.getCenter(find.byType(DPad));
    expect(dpad.dx, greaterThan(screen.width / 2));
    expect(dpad.dy, lessThan(screen.height / 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved layout also changes the size, not only the place', (
    tester,
  ) async {
    // Measured against a control that was not resized, in the same frame:
    // restarting the app inside one test reuses the cached preferences,
    // and a ratio does not depend on the screen the test runs at.
    await startApp(
      tester,
      prefs: {
        'layout': PadLayout.defaults
            .with_(ControlId.dpad, const ControlPlacement(-0.36, 1, 1.5))
            .encode(),
      },
    );

    final dpad = tester.getSize(find.byType(DPad)).width;
    final stick = tester.getSize(find.byType(AnalogStick).first).width;
    // Both are drawn from the same cluster unit: the D-pad at 0.92 of it
    // and the stick at 0.84, so a 1.5x D-pad is 0.92 * 1.5 / 0.84 wider.
    expect(dpad / stick, closeTo(0.92 * 1.5 / 0.84, 0.02));
    expect(tester.takeException(), isNull);
  });
  testWidgets('the shipped layout carries the printed wordmark', (
    tester,
  ) async {
    await startApp(tester);
    expect(find.text('PHOCON'), findsOneWidget);
  });

  testWidgets('a rearranged pad drops the wordmark', (tester) async {
    // A control can now be put anywhere, the lettering included, and a
    // D-pad sitting on a logo looks like a bug rather than a choice.
    // Separate test, not a second start: restarting inside one test reuses
    // the cached preferences.
    await startApp(
      tester,
      prefs: {
        'profiles': onlyProfile(
          PadLayout.defaults.with_(
            ControlId.dpad,
            const ControlPlacement(0, 0),
          ),
        ),
      },
    );
    expect(find.text('PHOCON'), findsNothing);
  });
  testWidgets('a layout saved by milestone 14 is still there after upgrading', (
    tester,
  ) async {
    // The old key held one layout and no profiles. Opening the app must
    // find it rather than silently reset the pad to the defaults.
    await startApp(
      tester,
      prefs: {
        'layout': PadLayout.defaults
            .with_(ControlId.dpad, const ControlPlacement(0.9, -0.9))
            .encode(),
      },
    );

    final screen = tester.getSize(find.byType(MaterialApp));
    final dpad = tester.getCenter(find.byType(DPad));
    expect(dpad.dx, greaterThan(screen.width / 2));
    expect(dpad.dy, lessThan(screen.height / 2));
  });

  // ------------------------------------------------------- milestone 15

  /// The whole set of profiles as stored.
  Future<LayoutProfiles> savedProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return LayoutProfiles.decode(prefs.getString('profiles'));
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('connection-pill')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('profile-menu')));
    await tester.pumpAndSettle();
  }

  testWidgets('the panel names the layout in use', (tester) async {
    await startApp(tester);
    await tester.tap(find.byKey(const Key('connection-pill')));
    await tester.pump();
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
    expect(find.text(defaultProfileName), findsOneWidget);
  });

  testWidgets('a new layout is named, starts from this one, and is active', (
    tester,
  ) async {
    await startApp(
      tester,
      prefs: {
        'profiles': onlyProfile(
          PadLayout.defaults.with_(
            ControlId.dpad,
            const ControlPlacement(0.4, 0.4),
          ),
        ),
      },
    );
    await openMenu(tester);
    await tester.tap(find.text('NEW LAYOUT…'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('layout-name')), 'Mario Kart');
    await tester.tap(find.byKey(const Key('name-save')));
    await tester.pumpAndSettle();

    final stored = await savedProfiles();
    expect(stored.names, [defaultProfileName, 'Mario Kart']);
    expect(stored.active, 'Mario Kart');
    // Copied from the arrangement that was on screen, not from the defaults.
    expect(stored.layout[ControlId.dpad], const ControlPlacement(0.4, 0.4));
    // And it drops straight into the editor, because that is why you made
    // it — with the panel out of the way, not sitting on top of it.
    expect(
      find.byType(EditableControl),
      findsNWidgets(ControlId.values.length),
    );
    expect(find.byKey(const Key('connect')), findsNothing);
  });

  testWidgets('a layout cannot be given a name already in use', (tester) async {
    await startApp(tester);
    await openMenu(tester);
    await tester.tap(find.text('NEW LAYOUT…'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('layout-name')),
      defaultProfileName,
    );
    await tester.tap(find.byKey(const Key('name-save')));
    await tester.pumpAndSettle();

    expect(find.text('There is already a layout called that.'), findsOneWidget);
    expect((await savedProfiles()).names, [defaultProfileName]);

    await tester.tap(find.byKey(const Key('name-cancel')));
    await tester.pumpAndSettle();
  });

  testWidgets('switching layouts redraws the pad and is remembered', (
    tester,
  ) async {
    final two = LayoutProfiles.initial
        .added(
          'Kart',
          PadLayout.defaults.with_(
            ControlId.dpad,
            const ControlPlacement(0.9, -0.9),
          ),
        )
        .switchedTo(defaultProfileName);
    await startApp(tester, prefs: {'profiles': two.encode()});

    final before = tester.getCenter(find.byType(DPad));
    await openMenu(tester);
    await tester.tap(find.text('Kart').last);
    await tester.pumpAndSettle();

    final after = tester.getCenter(find.byType(DPad));
    expect(after.dx, greaterThan(before.dx));
    expect(after.dy, lessThan(before.dy));
    expect((await savedProfiles()).active, 'Kart');
  });

  testWidgets('deleting asks first, and falls back to another layout', (
    tester,
  ) async {
    final two = LayoutProfiles.initial.added('Kart', PadLayout.defaults);
    await startApp(tester, prefs: {'profiles': two.encode()});

    await openMenu(tester);
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-cancel')));
    await tester.pumpAndSettle();
    expect((await savedProfiles()).names.length, 2); // nothing lost

    await tester.tap(find.byKey(const Key('profile-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();

    final stored = await savedProfiles();
    expect(stored.names, [defaultProfileName]);
    expect(stored.active, defaultProfileName);
  });

  testWidgets('the editor bar says which layout is being arranged', (
    tester,
  ) async {
    final two = LayoutProfiles.initial.added(
      'Street Fighter',
      PadLayout.defaults,
    );
    await startApp(tester, prefs: {'profiles': two.encode()});
    await openEditor(tester);
    expect(find.byKey(const Key('editing-profile')), findsOneWidget);
    expect(find.text('STREET FIGHTER'), findsOneWidget);
  });
}
