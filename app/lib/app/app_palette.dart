import 'package:flutter/material.dart';

enum AppPalette {
  midnight('Midnight', 0xFF315EA8, 0xFF8DAFE6, Icons.nightlight_round),
  neonPink('Neon Pink', 0xFF963F67, 0xFFD093AD, Icons.favorite_rounded),
  electricBlue('Electric Blue', 0xFF226685, 0xFF82B7D0, Icons.bolt_rounded),
  golden('Golden', 0xFF795B23, 0xFFC9AE70, Icons.auto_awesome_rounded),
  cyberPurple('Cyber Purple', 0xFF674995, 0xFFB79BD6, Icons.blur_on_rounded),
  matrix('Matrix', 0xFF38654C, 0xFF93C1A5, Icons.terminal_rounded),
  ember('Ember', 0xFF974B37, 0xFFDBA08A, Icons.local_fire_department_rounded),
  sage('Sage', 0xFF506449, 0xFFA8BA98, Icons.eco_outlined),
  slate('Slate', 0xFF4E6178, 0xFFA4B5CB, Icons.layers_outlined),
  pureWhite('Pure White', 0xFF242424, 0xFF242424, Icons.light_mode_outlined),
  pureBlack('Pure Black', 0xFFDADADA, 0xFFDADADA, Icons.dark_mode_outlined);

  const AppPalette(this.label, this.lightAccent, this.darkAccent, this.icon);

  final String label;
  final int lightAccent;
  final int darkAccent;
  final IconData icon;

  Brightness? get fixedBrightness => switch (this) {
    pureWhite => Brightness.light,
    pureBlack => Brightness.dark,
    _ => null,
  };

  Color accent(bool dark) => Color(dark ? darkAccent : lightAccent);
}
