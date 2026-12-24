// The look: a moulded grey console pad with red buttons, in the spirit of the
// third-generation controllers (and their modern reissues).
//
// Everything on screen is drawn from this one palette, so the controller reads
// as a single piece of plastic rather than a collection of widgets.

import 'package:flutter/material.dart';

class Retro {
  Retro._();

  /// The shell: light, slightly warm plastic.
  static const shell = Color(0xFFCFCBC0);
  static const shellLight = Color(0xFFE9E5DB);
  static const shellDark = Color(0xFFA7A295);
  static const shellDeep = Color(0xFF86826F);

  /// Moulded-in parts: D-pad, stick dishes, knobs.
  static const charcoal = Color(0xFF2C2C31);
  static const charcoalLight = Color(0xFF4A4A52);
  static const charcoalDeep = Color(0xFF17171A);

  /// The buttons.
  static const red = Color(0xFFBE3A2B);
  static const redLight = Color(0xFFD9594A);
  static const redDark = Color(0xFF8A2318);

  /// Text: ink printed on the shell, cream engraved on dark parts.
  static const ink = Color(0xFF3B382F);
  static const inkFaint = Color(0xFF6E6A5C);
  static const cream = Color(0xFFF2EFE6);

  /// The status lamp.
  static const ledOn = Color(0xFF3FAF6C);
  static const ledWait = Color(0xFFD9A32B);
  static const ledOff = Color(0xFFB03A2B);

  /// Small printed labels: wide, upper case, like silk-screened lettering.
  static TextStyle label(double size, {Color color = ink}) => TextStyle(
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: size * 0.14,
    color: color,
  );

  /// A part moulded *into* the shell: dark inside, with a lit bottom edge and
  /// a shadowed top edge, so it reads as a hollow rather than a sticker.
  static List<BoxShadow> recess(double depth) => [
    BoxShadow(
      color: shellDeep.withValues(alpha: 0.55),
      offset: Offset(0, -depth * 0.3),
      blurRadius: depth,
    ),
    BoxShadow(
      color: shellLight.withValues(alpha: 0.9),
      offset: Offset(0, depth * 0.5),
      blurRadius: depth * 0.8,
    ),
  ];

  /// A part standing *proud* of the shell, lit from above.
  static List<BoxShadow> raised(double depth) => [
    BoxShadow(
      color: shellDeep.withValues(alpha: 0.5),
      offset: Offset(0, depth * 0.45),
      blurRadius: depth,
    ),
  ];
}
