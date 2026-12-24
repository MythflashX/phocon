// Milestone 14: the saved layout.

import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/layout.dart';

void main() {
  group('placements', () {
    test('a control cannot be dragged off the screen', () {
      const middle = ControlPlacement(0, 0);
      expect(middle.movedBy(5, 5), const ControlPlacement(1, 1));
      expect(middle.movedBy(-5, -5), const ControlPlacement(-1, -1));
    });

    test('a control cannot be pinched away to nothing, or past the edge', () {
      const p = ControlPlacement(0, 0);
      expect(p.scaledTo(0.01).scale, minScale);
      expect(p.scaledTo(99).scale, maxScale);
      expect(p.scaledTo(1.4).scale, 1.4);
    });

    test('moving keeps the size, resizing keeps the place', () {
      const p = ControlPlacement(0.3, -0.4, 1.5);
      expect(p.movedBy(0.1, 0.1).scale, 1.5);
      expect(p.scaledTo(0.8), const ControlPlacement(0.3, -0.4, 0.8));
    });
  });

  group('saving and loading', () {
    test('a layout survives a round trip', () {
      final moved = PadLayout.defaults
          .with_(ControlId.dpad, const ControlPlacement(0.5, -0.5, 1.3))
          .with_(ControlId.menu, const ControlPlacement(-1, 1));
      final back = PadLayout.decode(moved.encode());
      expect(back[ControlId.dpad], const ControlPlacement(0.5, -0.5, 1.3));
      expect(back[ControlId.menu], const ControlPlacement(-1, 1));
      expect(back[ControlId.faceButtons], PadLayout.defaults[ControlId.faceButtons]);
    });

    test('nothing saved means the layout the pad shipped with', () {
      expect(PadLayout.decode(null).isDefault, isTrue);
      expect(PadLayout.decode('').isDefault, isTrue);
    });

    test('a damaged file does not leave the pad unusable', () {
      for (final rubbish in ['{', 'null', '[]', '"hello"', '{"dpad":3}']) {
        expect(PadLayout.decode(rubbish).isDefault, isTrue, reason: rubbish);
      }
    });

    test('one unreadable control does not discard the others', () {
      final moved = PadLayout.defaults.with_(
        ControlId.dpad,
        const ControlPlacement(0.5, 0.5),
      );
      final damaged = moved.encode().replaceFirst(
        '"menu":{"x":0.0,"y":-0.3}',
        '"menu":"gone"',
      );
      final back = PadLayout.decode(damaged);
      expect(back[ControlId.dpad], const ControlPlacement(0.5, 0.5));
      expect(back[ControlId.menu], PadLayout.defaults[ControlId.menu]);
    });

    test('an out-of-range saved value is pulled back into range', () {
      final back = PadLayout.decode(
        '{"dpad":{"x":9,"y":-9,"scale":40},"menu":{"x":0,"y":0}}',
      );
      expect(back[ControlId.dpad], const ControlPlacement(1, -1, maxScale));
    });

    test('a non-finite saved value is refused, not propagated', () {
      // NaN and Infinity are not JSON, but a hand-edited file may hold them
      // as strings or as 1e999, which parses to Infinity.
      final back = PadLayout.decode('{"dpad":{"x":1e999,"y":0}}');
      expect(back[ControlId.dpad], PadLayout.defaults[ControlId.dpad]);
    });
  });

  group('the defaults', () {
    test('are the positions the pad was drawn with', () {
      // Milestones 10-12 chose these by hand on a real phone; the editor
      // must start from them, not from something tidier.
      expect(PadLayout.defaults[ControlId.shoulderLeft], const ControlPlacement(-1, -1));
      expect(PadLayout.defaults[ControlId.stickLeft], const ControlPlacement(-0.98, 0));
      expect(PadLayout.defaults[ControlId.faceButtons], const ControlPlacement(0.98, 0.12));
      expect(PadLayout.defaults[ControlId.dpad], const ControlPlacement(-0.36, 1));
      expect(PadLayout.defaults[ControlId.stickRight], const ControlPlacement(0.38, 1));
      expect(PadLayout.defaults[ControlId.menu], const ControlPlacement(0, -0.3));
    });

    test('every control is placeable and named', () {
      for (final id in ControlId.values) {
        expect(PadLayout.defaults.placements.containsKey(id), isTrue, reason: id.name);
        expect(id.label, isNotEmpty);
        expect(id.baseSize, greaterThan(0));
      }
    });

    test('isDefault notices a single moved control', () {
      expect(PadLayout.defaults.isDefault, isTrue);
      final moved = PadLayout.defaults.with_(
        ControlId.dpad,
        const ControlPlacement(0, 0),
      );
      expect(moved.isDefault, isFalse);
    });
  });
}
