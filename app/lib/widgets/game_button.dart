// A controller button that reports press and release, not "tap".
//
// It is a capsule [width] wide and [size] tall. Leaving width out gives a
// circle, because a capsule whose width equals its height is one: that is how
// the same widget draws both the round face buttons and the Start/Select pills.

import 'package:flutter/material.dart';

class GameButton extends StatefulWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.size = 96,
    this.width,
    this.color = const Color(0xFF2E7D6F),
  });

  final String label;

  /// Called with true when the first finger lands, false when the last one leaves.
  final ValueChanged<bool> onChanged;

  /// Height of the button, and its width unless [width] says otherwise.
  final double size;

  /// Width, for a capsule wider than it is tall. Defaults to [size].
  final double? width;
  final Color color;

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
    return Listener(
      // Listener reports raw pointer events immediately; GestureDetector's
      // onTap would wait to decide whether the touch is a tap or a drag.
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1,
        duration: const Duration(milliseconds: 50),
        child: Container(
          width: widget.width ?? widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.size / 2),
            color: _pressed
                ? Color.lerp(widget.color, Colors.white, 0.25)
                : widget.color,
            border: Border.all(color: Colors.white24, width: 2),
            boxShadow: _pressed
                ? null
                : const [BoxShadow(blurRadius: 8, offset: Offset(0, 3))],
          ),
          // A long label on a narrow capsule ("SELECT") is scaled down to
          // fit instead of overflowing.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.size * 0.2),
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: widget.size * 0.4,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: widget.size * 0.02,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
