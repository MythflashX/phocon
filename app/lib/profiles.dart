// Milestone 15: more than one layout, each with a name.
//
// A fighting game wants a big D-pad and six face buttons under the right
// thumb; a kart racer wants the shoulders large and the sticks out of the
// way. Those are different arrangements of the same pad, and milestone 14
// only had room for one of them, so rearranging meant losing the other.
//
// A profile is a named PadLayout. One of them is active; the editor edits
// that one, and switching is two taps from the connection panel.

import 'dart:convert';

import 'layout.dart';

/// The name a first layout gets, and the one the editor falls back to.
const String defaultProfileName = 'Default';

/// The longest name worth having: it has to fit on a bar across the pad.
const int maxProfileNameLength = 20;

/// Returns what is wrong with [name] as a profile name, or null.
///
/// [taken] is the names already in use; a profile may keep its own name,
/// so pass the current one as [self] when renaming.
String? validateProfileName(
  String name,
  Iterable<String> taken, {
  String? self,
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'Give the layout a name.';
  if (trimmed.length > maxProfileNameLength) {
    return 'Keep it to $maxProfileNameLength characters.';
  }
  final clash = taken.any(
    (other) =>
        other.toLowerCase() == trimmed.toLowerCase() &&
        other.toLowerCase() != self?.toLowerCase(),
  );
  if (clash) return 'There is already a layout called that.';
  return null;
}

/// Every saved layout, and which one is in use.
class LayoutProfiles {
  LayoutProfiles(this.profiles, this.active)
    : assert(profiles.isNotEmpty, 'there is always at least one profile');

  /// Name to layout, in the order they were made. A LinkedHashMap, as all
  /// Dart maps are, so the order the player sees does not shuffle.
  final Map<String, PadLayout> profiles;

  /// The name of the profile being played and edited.
  final String active;

  /// One profile always exists, so this never has to guess.
  static LayoutProfiles get initial =>
      LayoutProfiles({defaultProfileName: PadLayout.defaults}, defaultProfileName);

  List<String> get names => profiles.keys.toList();

  PadLayout get layout => profiles[active] ?? PadLayout.defaults;

  bool get canDelete => profiles.length > 1;

  /// The active profile, rearranged. Every edit goes through here, so a
  /// change can only ever touch the layout being edited.
  LayoutProfiles replacing(PadLayout layout) =>
      LayoutProfiles({...profiles, active: layout}, active);

  LayoutProfiles switchedTo(String name) =>
      profiles.containsKey(name) ? LayoutProfiles(profiles, name) : this;

  /// Adds a profile and makes it active. A new layout starts from [from],
  /// which is normally the one on screen: tweaking the arrangement you
  /// already have beats starting from the defaults every time.
  LayoutProfiles added(String name, PadLayout from) {
    final trimmed = name.trim();
    return LayoutProfiles({...profiles, trimmed: from}, trimmed);
  }

  /// Renames the active profile, keeping its place in the list.
  LayoutProfiles renamedActive(String name) {
    final trimmed = name.trim();
    if (trimmed == active) return this;
    return LayoutProfiles({
      for (final entry in profiles.entries)
        if (entry.key == active) trimmed: entry.value else entry.key: entry.value,
    }, trimmed);
  }

  /// Deletes the active profile and falls back to the first one left.
  /// Refused when it is the only one: a pad with no layout cannot be drawn.
  LayoutProfiles removedActive() {
    if (!canDelete) return this;
    final left = {...profiles}..remove(active);
    return LayoutProfiles(left, left.keys.first);
  }

  String encode() => jsonEncode({
    'active': active,
    'profiles': {
      for (final entry in profiles.entries)
        entry.key: jsonDecode(entry.value.encode()),
    },
  });

  /// Reads the saved profiles.
  ///
  /// [legacy] is the single layout milestone 14 saved under its own key.
  /// When there are no profiles yet but that layout exists, it becomes the
  /// first profile: upgrading the app must not throw away the arrangement
  /// somebody spent ten minutes on.
  static LayoutProfiles decode(String? stored, {String? legacy}) {
    final Object? data = _parse(stored);
    if (data is Map) {
      final raw = data['profiles'];
      if (raw is Map && raw.isNotEmpty) {
        final profiles = <String, PadLayout>{
          for (final entry in raw.entries)
            if (entry.key is String && (entry.key as String).trim().isNotEmpty)
              entry.key as String: PadLayout.decode(jsonEncode(entry.value)),
        };
        if (profiles.isNotEmpty) {
          final active = data['active'];
          return LayoutProfiles(
            profiles,
            active is String && profiles.containsKey(active)
                ? active
                : profiles.keys.first,
          );
        }
      }
    }
    if (legacy != null && legacy.isNotEmpty) {
      return LayoutProfiles(
        {defaultProfileName: PadLayout.decode(legacy)},
        defaultProfileName,
      );
    }
    return initial;
  }

  static Object? _parse(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    try {
      return jsonDecode(stored);
    } on FormatException {
      return null;
    }
  }
}
