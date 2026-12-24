// Milestone 15: named layouts.

import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/layout.dart';
import 'package:phocon/profiles.dart';

const fight = ControlPlacement(0.5, 0.5, 1.4);
const kart = ControlPlacement(-0.2, 0.9);

PadLayout layoutWith(ControlPlacement p) =>
    PadLayout.defaults.with_(ControlId.dpad, p);

void main() {
  group('keeping several layouts', () {
    test('a fresh install has one profile, and it is the shipped layout', () {
      final profiles = LayoutProfiles.initial;
      expect(profiles.names, [defaultProfileName]);
      expect(profiles.layout.isDefault, isTrue);
      expect(profiles.canDelete, isFalse); // never leave the pad with none
    });

    test('a new profile starts from the one on screen and becomes active', () {
      final profiles = LayoutProfiles.initial
          .replacing(layoutWith(fight))
          .added('Mario Kart', layoutWith(fight));
      expect(profiles.active, 'Mario Kart');
      expect(profiles.layout[ControlId.dpad], fight);
      expect(profiles.names, [defaultProfileName, 'Mario Kart']);
    });

    test('editing one layout leaves the others alone', () {
      var profiles = LayoutProfiles.initial
          .replacing(layoutWith(fight))
          .added('Mario Kart', PadLayout.defaults)
          .replacing(layoutWith(kart));

      expect(profiles.layout[ControlId.dpad], kart);
      profiles = profiles.switchedTo(defaultProfileName);
      expect(profiles.layout[ControlId.dpad], fight);
    });

    test('switching to a name that is not there changes nothing', () {
      final profiles = LayoutProfiles.initial;
      expect(profiles.switchedTo('Nope').active, defaultProfileName);
    });

    test('renaming keeps the layout and its place in the list', () {
      final profiles = LayoutProfiles.initial
          .added('B', PadLayout.defaults)
          .added('C', PadLayout.defaults)
          .switchedTo('B')
          .replacing(layoutWith(fight))
          .renamedActive('Street Fighter');

      expect(profiles.names, [defaultProfileName, 'Street Fighter', 'C']);
      expect(profiles.active, 'Street Fighter');
      expect(profiles.layout[ControlId.dpad], fight);
    });

    test('deleting falls back to another profile', () {
      final profiles = LayoutProfiles.initial
          .added('Mario Kart', layoutWith(kart))
          .removedActive();
      expect(profiles.names, [defaultProfileName]);
      expect(profiles.active, defaultProfileName);
    });

    test('the last profile cannot be deleted', () {
      final only = LayoutProfiles.initial;
      expect(only.removedActive().names, [defaultProfileName]);
    });

    test('names are trimmed when they are set', () {
      final profiles = LayoutProfiles.initial.added('  Kart  ', PadLayout.defaults);
      expect(profiles.active, 'Kart');
      expect(profiles.names, contains('Kart'));
    });
  });

  group('naming rules', () {
    test('a name must be something', () {
      expect(validateProfileName('', []), isNotNull);
      expect(validateProfileName('   ', []), isNotNull);
    });

    test('a name must fit on the bar', () {
      expect(validateProfileName('x' * maxProfileNameLength, []), isNull);
      expect(validateProfileName('x' * (maxProfileNameLength + 1), []), isNotNull);
    });

    test('two layouts cannot share a name, whatever the case', () {
      expect(validateProfileName('Kart', ['Kart']), isNotNull);
      expect(validateProfileName('kart', ['Kart']), isNotNull);
      expect(validateProfileName('Karts', ['Kart']), isNull);
    });

    test('a profile may keep its own name while being renamed', () {
      expect(validateProfileName('Kart', ['Kart'], self: 'Kart'), isNull);
      // Changing only the case of its own name is still fine.
      expect(validateProfileName('KART', ['Kart'], self: 'Kart'), isNull);
    });
  });

  group('saving and loading', () {
    test('profiles survive a round trip', () {
      final saved = LayoutProfiles.initial
          .replacing(layoutWith(fight))
          .added('Mario Kart', layoutWith(kart))
          .encode();

      final back = LayoutProfiles.decode(saved);
      expect(back.names, [defaultProfileName, 'Mario Kart']);
      expect(back.active, 'Mario Kart');
      expect(back.layout[ControlId.dpad], kart);
      expect(back.switchedTo(defaultProfileName).layout[ControlId.dpad], fight);
    });

    test('the single layout from milestone 14 becomes the first profile', () {
      // Upgrading must not throw away an arrangement somebody made.
      final old = layoutWith(fight).encode();
      final back = LayoutProfiles.decode(null, legacy: old);
      expect(back.names, [defaultProfileName]);
      expect(back.layout[ControlId.dpad], fight);
    });

    test('profiles win over the old single layout once they exist', () {
      final saved = LayoutProfiles.initial.added('Kart', layoutWith(kart)).encode();
      final back = LayoutProfiles.decode(saved, legacy: layoutWith(fight).encode());
      expect(back.names, [defaultProfileName, 'Kart']);
      expect(back.layout[ControlId.dpad], kart);
    });

    test('nothing saved at all gives one default profile', () {
      expect(LayoutProfiles.decode(null).names, [defaultProfileName]);
      expect(LayoutProfiles.decode('').layout.isDefault, isTrue);
    });

    test('a damaged file does not leave the pad without a layout', () {
      for (final rubbish in [
        '{',
        'null',
        '[]',
        '{"profiles":{}}',
        '{"profiles":[]}',
        '{"active":"gone"}',
      ]) {
        final back = LayoutProfiles.decode(rubbish);
        expect(back.profiles, isNotEmpty, reason: rubbish);
        expect(back.profiles.containsKey(back.active), isTrue, reason: rubbish);
      }
    });

    test('an active name pointing at nothing falls back to a real one', () {
      final back = LayoutProfiles.decode(
        '{"active":"missing","profiles":{"Kart":{"dpad":{"x":0,"y":0}}}}',
      );
      expect(back.active, 'Kart');
    });
  });
}
