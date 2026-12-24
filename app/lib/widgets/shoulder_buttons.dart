// The shoulders: L1/L2 on one side, R1/R2 on the other.
//
// A real pad puts these under the index fingers, where a thumb cannot reach
// and nothing can be pressed by accident. A phone has no such place, so they
// go in the top corners instead — the only part of the glass a hand holding
// the phone in landscape can reach without letting go of it.
//
// The trigger sits above the bumper, as it does on the pads this copies: on
// those the trigger is the one further from the palm.

import 'package:flutter/material.dart';

import '../retro.dart';
import 'game_button.dart';

class ShoulderButtons extends StatelessWidget {
  const ShoulderButtons({
    super.key,
    required this.side,
    required this.onChanged,
    this.size = 120,
  });

  /// 'l' for the left pair (L2 over L1), 'r' for the right pair.
  final String side;

  /// Same signature as every other cluster: (button name, pressed).
  final void Function(String name, bool pressed) onChanged;

  /// Width of the pair; each pill is this wide.
  final double size;

  @override
  Widget build(BuildContext context) {
    final height = size * 0.34;
    final gap = size * 0.1;

    Widget pill(String name) => GameButton(
      label: name.toUpperCase(),
      size: height,
      width: size,
      color: Retro.charcoal,
      labelColor: Retro.cream,
      onChanged: (pressed) => onChanged(name, pressed),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: side == 'l'
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [pill('${side}2'), SizedBox(height: gap), pill('${side}1')],
    );
  }
}
