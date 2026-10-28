// A, B, X and Y in the Xbox diamond: Y top, X left, B right, A bottom.

import 'package:flutter/material.dart';

import 'game_button.dart';

class FaceButtons extends StatelessWidget {
  const FaceButtons({super.key, required this.onChanged, this.size = 180});

  /// Same signature as the D-pad: (button name, pressed).
  final void Function(String name, bool pressed) onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = size / 3; // each button fills one cell of a 3 x 3 grid

    Widget button(String name, Color color, Alignment at) => Align(
      alignment: at,
      child: GameButton(
        label: name.toUpperCase(),
        size: b,
        color: color,
        onChanged: (pressed) => onChanged(name, pressed),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          button('y', const Color(0xFFC9A227), Alignment.topCenter),
          button('x', const Color(0xFF2F6FD6), Alignment.centerLeft),
          button('b', const Color(0xFFC8433A), Alignment.centerRight),
          button('a', const Color(0xFF3B9A4A), Alignment.bottomCenter),
        ],
      ),
    );
  }
}
