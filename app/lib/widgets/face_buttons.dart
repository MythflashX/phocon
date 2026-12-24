// A, B, X and Y in the Xbox diamond: Y top, X left, B right, A bottom.
//
// The colours are the pad's, not the console's: A and B — the two keys a
// third-generation machine had — are red, and X and Y are ivory, so the pair
// a game asks for most is the pair the thumb finds without looking.

import 'package:flutter/material.dart';

import '../retro.dart';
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
        labelColor: color == Retro.red ? Retro.cream : Retro.ink,
        onChanged: (pressed) => onChanged(name, pressed),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          button('y', Retro.shellLight, Alignment.topCenter),
          button('x', Retro.shellLight, Alignment.centerLeft),
          button('b', Retro.red, Alignment.centerRight),
          button('a', Retro.red, Alignment.bottomCenter),
        ],
      ),
    );
  }
}
