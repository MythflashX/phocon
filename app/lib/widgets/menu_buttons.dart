// SELECT and START: the two small capsules in the middle of a controller.
//
// They sit between the thumbs, where a mis-hit during play is least likely,
// and they are deliberately smaller than the face buttons: pausing a game by
// accident is worse than having to aim for a moment.

import 'package:flutter/material.dart';

import 'game_button.dart';

class MenuButtons extends StatelessWidget {
  const MenuButtons({super.key, required this.onChanged, this.size = 120});

  /// Same signature as the D-pad and the face buttons: (button name, pressed).
  final void Function(String name, bool pressed) onChanged;

  /// Width of the cluster. Each capsule is this wide and a third as tall.
  final double size;

  @override
  Widget build(BuildContext context) {
    final height = size / 3;

    Widget pill(String name) => GameButton(
      label: name.toUpperCase(),
      size: height,
      width: size,
      color: const Color(0xFF3B444F),
      onChanged: (pressed) => onChanged(name, pressed),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        pill('select'),
        SizedBox(height: height * 0.6),
        pill('start'),
      ],
    );
  }
}
