import 'package:flutter/material.dart';

import '../app_palette.dart';

class AppTheme {
  static ThemeData buildTheme({
    required AppPalette palette,
    required bool dark,
  }) {
    final brightness =
        palette.fixedBrightness ?? (dark ? Brightness.dark : Brightness.light);
    final night = brightness == Brightness.dark;
    final monochrome = palette.fixedBrightness != null;
    final accent = palette.accent(night);
    Color shade(int daylight, int evening) {
      final neutral = Color(night ? evening : daylight);
      return monochrome
          ? neutral
          : Color.alphaBlend(accent.withValues(alpha: .05), neutral);
    }

    final background = monochrome
        ? (night ? Colors.black : Colors.white)
        : shade(0xFFF6F7F9, 0xFF11141A);
    final surface = monochrome ? background : shade(0xFFFFFFFF, 0xFF191D24);
    final alternate = shade(0xFFF0F1F4, 0xFF22262E);
    final text = Color(night ? 0xFFE6E8ED : 0xFF1E2229);
    final muted = Color(night ? 0xFFAEB5C2 : 0xFF4F5867);
    final border = shade(0xFFD8DCE2, 0xFF363B45);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: night ? const Color(0xFF111419) : Colors.white,
          primaryContainer: Color.alphaBlend(
            accent.withValues(alpha: .15),
            surface,
          ),
          onPrimaryContainer: text,
          secondary: accent,
          secondaryContainer: Color.alphaBlend(
            accent.withValues(alpha: .14),
            surface,
          ),
          onSecondaryContainer: text,
          onSecondary: night ? const Color(0xFF111419) : Colors.white,
          surface: surface,
          surfaceDim: background,
          surfaceBright: surface,
          surfaceContainerLowest: background,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: alternate,
          surfaceContainerHighest: alternate,
          onSurface: text,
          onSurfaceVariant: muted,
          outline: border,
          outlineVariant: border,
          surfaceTint: Colors.transparent,
        );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: surface,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      visualDensity: VisualDensity.compact,
      scrollbarTheme: ScrollbarThemeData(
        interactive: true,
        thickness: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? 10 : 6,
        ),
        radius: const Radius.circular(6),
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        bodyMedium: TextStyle(fontSize: 13, color: muted),
      ),
    );
  }
}
