// SELECT and START: the two small pills in the middle of a controller.
//
// They sit between the thumbs, where a mis-hit during play is least likely,
// and they are deliberately smaller than the face buttons: pausing a game by
// accident is worse than having to aim for a moment. On the pads this one is
// drawn after, they are grey, not red — only the action buttons are red.

import 'package:flutter/material.dart';

import '../retro.dart';
import 'game_button.dart';

class MenuButtons extends StatelessWidget {
  const MenuButtons({super.key, required this.onChanged, this.size = 160});

  /// Same signature as the D-pad and the face buttons: (button name, pressed).
  final void Function(String name, bool pressed) onChanged;

  /// Width of the whole cluster; the two pills share it.
  final double size;

  @override
  Widget build(BuildContext context) {
    final gap = size * 0.08;
    final width = (size - gap) / 2;
    final height = width * 0.36;

    Widget pill(String name) => GameButton(
      label: name.toUpperCase(),
      size: height,
      width: width,
      color: Retro.shellDark,
      labelColor: Retro.ink,
      onChanged: (pressed) => onChanged(name, pressed),
    );

    return SizedBox(
      width: size,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [pill('select'), SizedBox(width: gap), pill('start')],
      ),
    );
  }
}
