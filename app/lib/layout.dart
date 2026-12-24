// Milestone 14: where the controls sit, and how big they are.
//
// Until now the layout was seven hardcoded positions in main.dart, chosen for
// one pair of thumbs. Hands differ, phones differ, and a game that only needs
// a D-pad wants it somewhere other than where a twin-stick shooter does, so
// the positions moved out here where they can be edited and saved.
//
// Positions are Alignment coordinates, -1 to 1, not pixels: the same saved
// layout then means the same thing on a 5-inch phone and on a tablet. Sizes
// are multipliers, not point sizes, for the same reason — everything is
// measured from one cluster unit that scales with the screen.

import 'dart:convert';

/// One thing that can be picked up and put somewhere else.
enum ControlId {
  shoulderLeft('L1 / L2', 0.78),
  shoulderRight('R1 / R2', 0.78),
  stickLeft('LEFT STICK', 0.84),
  faceButtons('A B X Y', 1.0),
  dpad('D-PAD', 0.92),
  stickRight('RIGHT STICK', 0.84),
  menu('SELECT / START', 1.05);

  const ControlId(this.label, this.baseSize);

  /// What the editor calls it.
  final String label;

  /// Its size as a fraction of the cluster unit, before the user's scale.
  /// These are the proportions the pad was drawn with; the scale slider
  /// multiplies them rather than replacing them.
  final double baseSize;
}

/// The smallest and largest a control may be made. Below half, a D-pad is
/// too small to hit reliably; above double, two controls cannot both fit.
const double minScale = 0.5;
const double maxScale = 2.0;

double _clampPosition(double v) => v.clamp(-1.0, 1.0);

/// Where one control sits and how big it is.
class ControlPlacement {
  const ControlPlacement(this.x, this.y, [this.scale = 1.0]);

  /// Alignment coordinates: -1 is left/top, 1 is right/bottom.
  final double x;
  final double y;

  /// Multiplier on [ControlId.baseSize].
  final double scale;

  ControlPlacement movedBy(double dx, double dy) =>
      ControlPlacement(_clampPosition(x + dx), _clampPosition(y + dy), scale);

  ControlPlacement scaledTo(double value) =>
      ControlPlacement(x, y, value.clamp(minScale, maxScale));

  Map<String, Object?> toJson() => {
    'x': _round(x),
    'y': _round(y),
    if (scale != 1.0) 'scale': _round(scale),
  };

  /// Reads one placement, or null if the stored value makes no sense.
  static ControlPlacement? fromJson(Object? data) {
    if (data is! Map) return null;
    final x = data['x'], y = data['y'], scale = data['scale'] ?? 1.0;
    if (x is! num || y is! num || scale is! num) return null;
    if (!x.isFinite || !y.isFinite || !scale.isFinite) return null;
    return ControlPlacement(
      _clampPosition(x.toDouble()),
      _clampPosition(y.toDouble()),
      scale.toDouble().clamp(minScale, maxScale),
    );
  }

  @override
  String toString() => 'ControlPlacement($x, $y, $scale)';

  @override
  bool operator ==(Object other) =>
      other is ControlPlacement &&
      other.x == x &&
      other.y == y &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(x, y, scale);
}

/// Two decimals is finer than a thumb can place something, and keeps the
/// saved string short.
double _round(double v) => (v * 100).roundToDouble() / 100;

/// Where every control sits.
class PadLayout {
  const PadLayout(this.placements);

  final Map<ControlId, ControlPlacement> placements;

  /// The layout the pad shipped with: shoulders in the top corners, left
  /// stick high on the left with the D-pad low and inboard of it, face
  /// buttons high on the right with the right stick low and inboard.
  static const PadLayout defaults = PadLayout({
    ControlId.shoulderLeft: ControlPlacement(-1, -1),
    ControlId.shoulderRight: ControlPlacement(1, -1),
    ControlId.stickLeft: ControlPlacement(-0.98, 0),
    ControlId.faceButtons: ControlPlacement(0.98, 0.12),
    ControlId.dpad: ControlPlacement(-0.36, 1),
    ControlId.stickRight: ControlPlacement(0.38, 1),
    ControlId.menu: ControlPlacement(0, -0.3),
  });

  ControlPlacement operator [](ControlId id) =>
      placements[id] ?? defaults.placements[id]!;

  PadLayout with_(ControlId id, ControlPlacement placement) =>
      PadLayout({...placements, id: placement});

  bool get isDefault => ControlId.values.every((id) => this[id] == defaults[id]);

  String encode() => jsonEncode({
    for (final id in ControlId.values) id.name: this[id].toJson(),
  });

  /// Reads a saved layout. Anything unreadable — absent, truncated, written
  /// by a version that named its controls differently — falls back to the
  /// defaults for whatever could not be read, rather than throwing away a
  /// layout that is mostly fine or leaving the pad unusable.
  static PadLayout decode(String? stored) {
    if (stored == null || stored.isEmpty) return defaults;
    final Object? data;
    try {
      data = jsonDecode(stored);
    } on FormatException {
      return defaults;
    }
    if (data is! Map) return defaults;
    return PadLayout({
      for (final id in ControlId.values)
        id: ControlPlacement.fromJson(data[id.name]) ?? defaults[id],
    });
  }
}
