// An on-screen analog stick: a thumb anywhere on the pad is a position,
// not a direction.
//
// Two things make a touch stick usable. A dead zone around the centre, so a
// resting thumb reads as zero; and a rate limit, because a finger dragging
// across the glass produces far more touch events than a game needs, and each
// one would otherwise be a Wi-Fi packet.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../retro.dart';

/// Called with the stick position: x and y from -1 to 1, positive is right
/// and down (the screen's own convention, and the kernel's for ABS axes).
typedef StickChanged = void Function(double x, double y);

/// The stick position for a touch at [position] on a pad of [size].
///
/// Inside [deadZone] of the radius the result is exactly zero. Outside it the
/// magnitude grows from 0 at the dead zone's edge to 1 at the rim, so the
/// stick does not jump to a quarter deflection the moment the thumb moves.
/// A thumb that slides past the rim stays at full deflection, like a real
/// stick hitting its gate.
Offset stickVector(Offset position, Size size, {double deadZone = 0.15}) {
  final offset = position - size.center(Offset.zero);
  final radius = size.shortestSide / 2;
  final distance = offset.distance;
  if (distance <= radius * deadZone) return Offset.zero;
  final reach = math.min(distance, radius) / radius;
  final magnitude = ((reach - deadZone) / (1 - deadZone)).clamp(0.0, 1.0);
  return offset / distance * magnitude;
}

class AnalogStick extends StatefulWidget {
  const AnalogStick({
    super.key,
    required this.onChanged,
    this.size = 150,
    this.label,
    this.minInterval = const Duration(milliseconds: 16),
  });

  final StickChanged onChanged;
  final double size;

  /// Drawn faintly in the middle: "L" or "R".
  final String? label;

  /// Shortest gap between two reports, so a dragging thumb cannot flood the
  /// network. 16 ms is about 60 reports a second, a frame apart.
  final Duration minInterval;

  @override
  State<AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<AnalogStick> {
  /// Where the knob is drawn, in stick coordinates (-1 … 1).
  Offset _position = Offset.zero;

  /// The last position reported, so nothing is said twice. It starts at the
  /// centre, which is where the receiver's axes already are: putting a thumb
  /// down in the middle of the pad is therefore silent.
  Offset _reported = Offset.zero;

  /// The finger owning the stick; a second finger on the same pad is ignored.
  int? _pointer;

  /// Set while a report is less than [AnalogStick.minInterval] old, with
  /// [_pending] marking a newer position that is waiting for it to expire.
  Timer? _cooldown;
  bool _pending = false;

  /// Two decimals is finer than a thumb on glass can aim, and keeps every
  /// message well inside the receiver's size limit.
  Offset _quantize(Offset v) => Offset(
    (v.dx * 100).roundToDouble() / 100,
    (v.dy * 100).roundToDouble() / 100,
  );

  /// A touch at [raw] (local pixels) becomes a stick position.
  void _move(Offset raw, {required bool immediately}) => _publish(
    _quantize(stickVector(raw, Size.square(widget.size))),
    immediately: immediately,
  );

  void _publish(Offset value, {required bool immediately}) {
    setState(() => _position = value);
    // Touching down and letting go must not wait for a rate limit: those are
    // the two moments the player feels.
    if (immediately) {
      _cooldown?.cancel();
      _cooldown = null;
      _report();
    } else if (_cooldown != null) {
      _pending = true; // the newest position goes out when the gap is up
    } else {
      _report();
    }
  }

  void _report() {
    _pending = false;
    if (_position == _reported) return; // a still thumb says nothing
    _reported = _position;
    widget.onChanged(_position.dx, _position.dy);
    _cooldown = Timer(widget.minInterval, () {
      _cooldown = null;
      if (_pending) _report();
    });
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _move(event.localPosition, immediately: true);
  }

  void _drag(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _move(event.localPosition, immediately: false);
  }

  /// Lifted or cancelled: the stick springs back to centre, and that is
  /// reported at once. A late report would leave the character walking.
  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _publish(Offset.zero, immediately: true); // the centre, not a touch
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    // Removed while deflected (the screen rebuilt): centre it.
    if (_position != Offset.zero) widget.onChanged(0, 0);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerMove: _drag,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _StickPainter(_position, widget.label),
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.position, this.label);

  final Offset position;
  final String? label;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final knobRadius = radius * 0.56;

    // A well moulded into the shell: dark inside, with a lit lower lip.
    canvas.drawCircle(
      centre.translate(0, radius * 0.04),
      radius,
      Paint()..color = Retro.shellLight,
    );
    canvas.drawCircle(centre, radius, Paint()..color = Retro.shellDark);
    canvas.drawCircle(
      centre,
      radius * 0.93,
      Paint()..color = Retro.charcoalDeep.withValues(alpha: 0.85),
    );

    // The knob travels up to the lip of the well, so its own radius stays in.
    final knob = centre + position * (radius * 0.93 - knobRadius);
    canvas.drawCircle(
      knob.translate(0, knobRadius * 0.12),
      knobRadius,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      knob,
      knobRadius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Retro.charcoalLight,
            Retro.charcoal,
            Retro.charcoalDeep,
          ],
        ).createShader(
          Rect.fromCircle(center: knob, radius: knobRadius),
        ),
    );
    // The red collar: the one bright detail on an otherwise grey pad.
    canvas.drawCircle(
      knob,
      knobRadius * 0.93,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = knobRadius * 0.11
        ..color = position == Offset.zero ? Retro.redDark : Retro.red,
    );

    // Last, so it stays readable: at rest the knob sits over the middle of
    // the well and would otherwise hide the letter completely.
    if (label != null) {
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: Retro.label(
            radius * 0.34,
            color: Retro.cream.withValues(alpha: 0.5),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, knob - text.size.center(Offset.zero));
    }
  }

  @override
  bool shouldRepaint(_StickPainter old) =>
      old.position != position || old.label != label;
}
