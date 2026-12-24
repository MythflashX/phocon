// A controller button that reports press and release, not "tap".
//
// It is a capsule [width] wide and [size] tall. Leaving width out gives a
// circle, because a capsule whose width equals its height is one: that is how
// the same widget draws both the round face buttons and the Start/Select pills.

import 'package:flutter/material.dart';

import '../retro.dart';

class GameButton extends StatefulWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.size = 96,
    this.width,
    this.color = Retro.red,
    this.labelColor = Retro.cream,
  });

  final String label;

  /// Called with true when the first finger lands, false when the last one leaves.
  final ValueChanged<bool> onChanged;

  /// Height of the button, and its width unless [width] says otherwise.
  final double size;

  /// Width, for a capsule wider than it is tall. Defaults to [size].
  final double? width;
  final Color color;

  /// Colour of the silk-screened label.
  final Color labelColor;

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  // Pointer ids currently touching this button. Two fingers on one button
  // must not cause a release when only one of them lifts.
  final Set<int> _pointers = {};

  bool get _pressed => _pointers.isNotEmpty;

  void _down(PointerDownEvent event) {
    final wasPressed = _pressed;
    setState(() => _pointers.add(event.pointer));
    if (!wasPressed) widget.onChanged(true);
  }

  // Up and cancel are handled the same way: Android cancels a touch when, for
  // example, a system gesture takes over. Treating cancel as release is what
  // prevents stuck buttons.
  void _up(PointerEvent event) {
    if (!_pointers.remove(event.pointer)) return;
    setState(() {});
    if (!_pressed) widget.onChanged(false);
  }

  @override
  void dispose() {
    // Widget removed while held (e.g. screen rebuilt): release it.
    if (_pressed) widget.onChanged(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.size / 2);
    // Pressed: the cap sinks into the shell, so it darkens and loses the
    // shadow it was casting.
    final face = _pressed
        ? Color.lerp(widget.color, Colors.black, 0.22)!
        : widget.color;
    return Listener(
      // Listener reports raw pointer events immediately; GestureDetector's
      // onTap would wait to decide whether the touch is a tap or a drag.
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: AnimatedScale(
        scale: _pressed ? 0.95 : 1,
        duration: const Duration(milliseconds: 50),
        child: Container(
          width: widget.width ?? widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: radius,
            // Lit from above, like a moulded cap under a ceiling light.
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(face, Colors.white, _pressed ? 0.04 : 0.16)!,
                face,
                Color.lerp(face, Colors.black, 0.18)!,
              ],
              stops: const [0, 0.55, 1],
            ),
            border: Border.all(
              color: Color.lerp(face, Colors.black, 0.4)!,
              width: widget.size * 0.035,
            ),
            boxShadow: _pressed ? null : Retro.raised(widget.size * 0.09),
          ),
          // A long label on a narrow capsule ("SELECT") is scaled down to
          // fit instead of overflowing.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.size * 0.2),
              child: Text(
                widget.label,
                style: Retro.label(
                  widget.size * 0.38,
                  color: widget.labelColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
