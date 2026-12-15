import 'package:flutter/material.dart';

enum AppPalette {
  midnight,
  neonPink,
  electricBlue,
  golden,
  cyberPurple,
  matrix,
  ember,
}

extension AppPaletteExtension on AppPalette {
  String get name {
    switch (this) {
      case AppPalette.midnight:
        return 'Midnight';

      case AppPalette.neonPink:
        return 'Neon Pink';

      case AppPalette.electricBlue:
        return 'Electric Blue';

      case AppPalette.golden:
        return 'Golden';

      case AppPalette.cyberPurple:
        return 'Cyber Purple';

      case AppPalette.matrix:
        return 'Matrix';

      case AppPalette.ember:
        return 'Ember';
    }
  }

  String get description {
    switch (this) {
      case AppPalette.midnight:
        return 'Deep blue simulator theme';

      case AppPalette.neonPink:
        return 'Neon pink cyber interface';

      case AppPalette.electricBlue:
        return 'Electric blue futuristic interface';

      case AppPalette.golden:
        return 'Dark gold premium interface';

      case AppPalette.cyberPurple:
        return 'Purple cyber-tech interface';

      case AppPalette.matrix:
        return 'Green terminal-inspired interface';

      case AppPalette.ember:
        return 'Dark orange ember interface';
    }
  }

  Color get primaryColor {
    switch (this) {
      case AppPalette.midnight:
        return const Color(0xFF4F8CFF);

      case AppPalette.neonPink:
        return const Color(0xFFFF2D95);

      case AppPalette.electricBlue:
        return const Color(0xFF00BFFF);

      case AppPalette.golden:
        return const Color(0xFFFFC107);

      case AppPalette.cyberPurple:
        return const Color(0xFF9B5CFF);

      case AppPalette.matrix:
        return const Color(0xFF00E676);

      case AppPalette.ember:
        return const Color(0xFFFF7043);
    }
  }

  IconData get icon {
    switch (this) {
      case AppPalette.midnight:
        return Icons.nightlight_round;

      case AppPalette.neonPink:
        return Icons.favorite_rounded;

      case AppPalette.electricBlue:
        return Icons.bolt_rounded;

      case AppPalette.golden:
        return Icons.auto_awesome_rounded;

      case AppPalette.cyberPurple:
        return Icons.blur_on_rounded;

      case AppPalette.matrix:
        return Icons.terminal_rounded;

      case AppPalette.ember:
        return Icons.local_fire_department_rounded;
    }
  }
}