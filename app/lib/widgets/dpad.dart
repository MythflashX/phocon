// An 8-way D-pad: one widget, so a thumb can roll between directions.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../retro.dart';

/// Called once per change: ('up', true) when up is pressed, ('up', false) when released.
typedef DirectionChanged = void Function(String direction, bool pressed);

/// Which directions a touch at [position] presses, on a D-pad of [size].
///
/// The centre (inside [deadZone] of the radius) presses nothing. Elsewhere the
/// circle is cut into eight 45° sectors: four straight directions and four
/// diagonals, which press two directions at once (up + right, ...).
Set<String> directionsAt(Offset position, Size size, {double deadZone = 0.25}) {
  final center = size.center(Offset.zero);
  final offset = position - center;
  final radius = size.shortestSide / 2;
  if (offset.distance < radius * deadZone) return {};

  // Screen y grows downwards, so atan2(dy, dx) is measured clockwise from "right".
  final degrees = math.atan2(offset.dy, offset.dx) * 180 / math.pi;
  final sector = ((degrees + 360 + 22.5) % 360) ~/ 45;
  return const [
    {'right'},
    {'down', 'right'},
    {'down'},
    {'down', 'left'},
    {'left'},
    {'up', 'left'},
    {'up'},
    {'up', 'right'},
  ][sector];
}

class DPad extends StatefulWidget {
  const DPad({super.key, required this.onChanged, this.size = 180});

  final DirectionChanged onChanged;
  final double size;

  @override
  State<DPad> createState() => _DPadState();
}

class _DPadState extends State<DPad> {
  // Directions pressed by each finger currently on the pad.
  final Map<int, Set<String>> _byPointer = {};
  Set<String> _pressed = {};

  void _update() {
    final now = _byPointer.values.fold(<String>{}, (all, d) => all..addAll(d));
    // Releases before presses: the receiver never sees more directions held
    // than the fingers actually cover.
    for (final d in _pressed.difference(now)) {
      widget.onChanged(d, false);
    }
    for (final d in now.difference(_pressed)) {
      widget.onChanged(d, true);
    }
    setState(() => _pressed = now);
  }

  void _track(PointerEvent event) {
    final size = Size.square(widget.size);
    _byPointer[event.pointer] = directionsAt(event.localPosition, size);
    _update();
  }

  void _untrack(PointerEvent event) {
    if (_byPointer.remove(event.pointer) != null) _update();
  }

  @override
  void dispose() {
    for (final d in _pressed) {
      widget.onChanged(d, false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _track,
      onPointerMove: _track,
      onPointerUp: _untrack,
      onPointerCancel: _untrack,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _DPadPainter(_pressed)),
      ),
    );
  }
}

class _DPadPainter extends CustomPainter {
  _DPadPainter(this.pressed);

  final Set<String> pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final arm = s / 3; // width of each arm of the cross
    final radius = Radius.circular(arm * 0.22);

    final arms = {
      'up': Rect.fromLTWH(arm, 0, arm, arm * 1.02),
      'down': Rect.fromLTWH(arm, 2 * arm - arm * 0.02, arm, arm * 1.02),
      'left': Rect.fromLTWH(0, arm, arm * 1.02, arm),
      'right': Rect.fromLTWH(2 * arm - arm * 0.02, arm, arm * 1.02, arm),
    };

    // The cross is one moulded piece: draw its silhouette once, with a soft
    // shadow under it, then light each pressed arm on top.
    final silhouette = Path();
    for (final rect in arms.values) {
      silhouette.addRRect(RRect.fromRectAndRadius(rect, radius));
    }
    // Slightly oversized: it has to swallow the rounded inner corners of the
    // four arms, or the shadow behind shows through as hairline seams.
    silhouette.addRect(Rect.fromLTWH(arm, arm, arm, arm).inflate(arm * 0.08));
    canvas.drawPath(
      silhouette.shift(Offset(0, s * 0.018)),
      Paint()
        ..color = Retro.shellDeep.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(silhouette, Paint()..color = Retro.charcoal);

    for (final MapEntry(key: name, value: rect) in arms.entries) {
      if (pressed.contains(name)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, radius),
          Paint()..color = Retro.charcoalLight,
        );
      }
      _drawArrow(canvas, rect, name, Paint()..color = Retro.cream);
    }

    // The dished centre of the rocker.
    final centre = Offset(s / 2, s / 2);
    canvas.drawCircle(
      centre,
      arm * 0.3,
      Paint()..color = Retro.charcoalDeep.withValues(alpha: 0.55),
    );
  }

  void _drawArrow(Canvas canvas, Rect rect, String name, Paint paint) {
    final c = rect.center;
    final h = rect.width / 6;
    final points = switch (name) {
      'up' => [c.translate(0, -h), c.translate(-h, h), c.translate(h, h)],
      'down' => [c.translate(0, h), c.translate(-h, -h), c.translate(h, -h)],
      'left' => [c.translate(-h, 0), c.translate(h, -h), c.translate(h, h)],
      _ => [c.translate(h, 0), c.translate(-h, -h), c.translate(-h, h)],
    };
    canvas.drawPath(Path()..addPolygon(points, true), paint);
  }

  @override
  bool shouldRepaint(_DPadPainter old) => old.pressed != pressed;
}
