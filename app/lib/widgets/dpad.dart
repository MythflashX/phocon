// An 8-way D-pad: one widget, so a thumb can roll between directions.

import 'dart:math' as math;

import 'package:flutter/material.dart';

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
    final idle = Paint()..color = const Color(0xFF2B323B);
    final lit = Paint()..color = const Color(0xFF4FB3A1);
    final arrow = Paint()..color = Colors.white70;

    final arms = {
      'up': Rect.fromLTWH(arm, 0, arm, arm),
      'down': Rect.fromLTWH(arm, 2 * arm, arm, arm),
      'left': Rect.fromLTWH(0, arm, arm, arm),
      'right': Rect.fromLTWH(2 * arm, arm, arm, arm),
    };
    canvas.drawRect(Rect.fromLTWH(arm, arm, arm, arm), idle);
    for (final MapEntry(key: name, value: rect) in arms.entries) {
      final paint = pressed.contains(name) ? lit : idle;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(arm / 6)),
        paint,
      );
      _drawArrow(canvas, rect, name, arrow);
    }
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
