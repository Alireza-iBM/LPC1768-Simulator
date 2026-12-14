import 'package:flutter/material.dart';

import '../app_palette.dart';

class AppTheme {
  static ThemeData buildTheme({
    required AppPalette palette,
    required bool dark,
  }) {
    final colors = _getColors(palette, dark);

    final colorScheme = ColorScheme(
      brightness: dark ? Brightness.dark : Brightness.light,

      primary: colors.primary,
      onPrimary: colors.onPrimary,

      secondary: colors.secondary,
      onSecondary: colors.onSecondary,

      error: colors.error,
      onError: colors.onError,

      surface: colors.surface,
      onSurface: colors.text,

      surfaceContainerHighest: colors.surfaceVariant,
      onSurfaceVariant: colors.textSecondary,

      outline: colors.border,
      outlineVariant: colors.border,

      shadow: Colors.black,
      scrim: Colors.black,

      inverseSurface: colors.text,
      onInverseSurface: colors.background,
      inversePrimary: colors.primary,
    );

    return ThemeData(
      useMaterial3: true,

      brightness: dark
          ? Brightness.dark
          : Brightness.light,

      colorScheme: colorScheme,

      scaffoldBackgroundColor:
          colors.background,

      canvasColor:
          colors.background,

      cardColor:
          colors.surface,

      dividerColor:
          colors.border,

      appBarTheme: AppBarTheme(
        backgroundColor:
            colors.background,
        foregroundColor:
            colors.text,
        elevation: 0,
      ),

      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(16),
          side: BorderSide(
            color: colors.border,
          ),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
      ),

      navigationRailTheme:
          NavigationRailThemeData(
        backgroundColor:
            colors.surface,
        selectedIconTheme:
            IconThemeData(
          color: colors.primary,
        ),
        unselectedIconTheme:
            IconThemeData(
          color: colors.textSecondary,
        ),
        selectedLabelTextStyle:
            TextStyle(
          color: colors.primary,
          fontWeight:
              FontWeight.w600,
        ),
        unselectedLabelTextStyle:
            TextStyle(
          color: colors.textSecondary,
        ),
        indicatorColor:
            colors.primary.withValues(alpha: 0.15),
      ),

      iconTheme: IconThemeData(
        color: colors.textSecondary,
      ),

      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: colors.text,
        ),

        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: colors.text,
        ),

        titleLarge: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: colors.text,
        ),

        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colors.textSecondary,
        ),

        bodyLarge: TextStyle(
          fontSize: 15,
          color: colors.textSecondary,
        ),

        bodyMedium: TextStyle(
          fontSize: 13,
          color: colors.textMuted,
        ),
      ),

      elevatedButtonTheme:
          ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor:
              colors.primary,
          foregroundColor:
              colors.onPrimary,
          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(10),
          ),
        ),
      ),

      outlinedButtonTheme:
          OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor:
              colors.primary,
          side: BorderSide(
            color: colors.primary
                .withValues(alpha: 0.6),
          ),
          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  static _ThemeColors _getColors(
    AppPalette palette,
    bool dark,
  ) {
    if (!dark) {
      return _lightColors(palette);
    }

    switch (palette) {
      case AppPalette.midnight:
        return _ThemeColors(
          background:
              const Color(0xFF0B1120),
          surface:
              const Color(0xFF151C2C),
          surfaceVariant:
              const Color(0xFF1D2940),
          border:
              const Color(0xFF263248),
          primary:
              const Color(0xFF4F8CFF),
          secondary:
              const Color(0xFF38BDF8),
          text:
              const Color(0xFFF8FAFC),
          textSecondary:
              const Color(0xFFCBD5E1),
          textMuted:
              const Color(0xFF94A3B8),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFF87171),
          onError:
              Colors.white,
        );

      case AppPalette.neonPink:
        return _ThemeColors(
          background:
              const Color(0xFF12070E),
          surface:
              const Color(0xFF1E0B17),
          surfaceVariant:
              const Color(0xFF2B1021),
          border:
              const Color(0xFF54203D),
          primary:
              const Color(0xFFFF2D95),
          secondary:
              const Color(0xFFFF6BC1),
          text:
              const Color(0xFFFFF1F8),
          textSecondary:
              const Color(0xFFF4B8D6),
          textMuted:
              const Color(0xFFB87B9B),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFFF6B81),
          onError:
              Colors.white,
        );

      case AppPalette.electricBlue:
        return _ThemeColors(
          background:
              const Color(0xFF050D14),
          surface:
              const Color(0xFF091923),
          surfaceVariant:
              const Color(0xFF0E2634),
          border:
              const Color(0xFF17465A),
          primary:
              const Color(0xFF00BFFF),
          secondary:
              const Color(0xFF38D9FF),
          text:
              const Color(0xFFE8FAFF),
          textSecondary:
              const Color(0xFFB5E8F5),
          textMuted:
              const Color(0xFF78AFC0),
          onPrimary:
              Colors.black,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFFF647C),
          onError:
              Colors.white,
        );

      case AppPalette.golden:
        return _ThemeColors(
          background:
              const Color(0xFF100D05),
          surface:
              const Color(0xFF1C1709),
          surfaceVariant:
              const Color(0xFF2A220E),
          border:
              const Color(0xFF514118),
          primary:
              const Color(0xFFFFC107),
          secondary:
              const Color(0xFFFFD54F),
          text:
              const Color(0xFFFFF8E1),
          textSecondary:
              const Color(0xFFE8D79C),
          textMuted:
              const Color(0xFFA9965F),
          onPrimary:
              Colors.black,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFFF7043),
          onError:
              Colors.white,
        );

      case AppPalette.cyberPurple:
        return _ThemeColors(
          background:
              const Color(0xFF0D0714),
          surface:
              const Color(0xFF170D21),
          surfaceVariant:
              const Color(0xFF241335),
          border:
              const Color(0xFF472866),
          primary:
              const Color(0xFF9B5CFF),
          secondary:
              const Color(0xFFC084FC),
          text:
              const Color(0xFFF7F0FF),
          textSecondary:
              const Color(0xFFD8BFF2),
          textMuted:
              const Color(0xFF9D7BB8),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFFF6B9D),
          onError:
              Colors.white,
        );

      case AppPalette.matrix:
        return _ThemeColors(
          background:
              const Color(0xFF030B06),
          surface:
              const Color(0xFF07150C),
          surfaceVariant:
              const Color(0xFF0D2415),
          border:
              const Color(0xFF1B4A29),
          primary:
              const Color(0xFF00E676),
          secondary:
              const Color(0xFF69F0AE),
          text:
              const Color(0xFFE9FFF1),
          textSecondary:
              const Color(0xFFA7D9B7),
          textMuted:
              const Color(0xFF639C73),
          onPrimary:
              Colors.black,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFFF5252),
          onError:
              Colors.white,
        );

      case AppPalette.ember:
        return _ThemeColors(
          background:
              const Color(0xFF120806),
          surface:
              const Color(0xFF1F0E09),
          surfaceVariant:
              const Color(0xFF30160D),
          border:
              const Color(0xFF5A2B19),
          primary:
              const Color(0xFFFF7043),
          secondary:
              const Color(0xFFFFAB91),
          text:
              const Color(0xFFFFF3EE),
          textSecondary:
              const Color(0xFFF2C1AE),
          textMuted:
              const Color(0xFFB98572),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFFF5252),
          onError:
              Colors.white,
        );
    }
  }

  static _ThemeColors _lightColors(
    AppPalette palette,
  ) {
    switch (palette) {
      case AppPalette.midnight:
        return _ThemeColors(
          background:
              const Color(0xFFF4F7FB),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFE8EEF8),
          border:
              const Color(0xFFD5DEED),
          primary:
              const Color(0xFF2563EB),
          secondary:
              const Color(0xFF0284C7),
          text:
              const Color(0xFF172033),
          textSecondary:
              const Color(0xFF475569),
          textMuted:
              const Color(0xFF64748B),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFDC2626),
          onError:
              Colors.white,
        );

      case AppPalette.neonPink:
        return _ThemeColors(
          background:
              const Color(0xFFFFF5FA),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFFFE5F0),
          border:
              const Color(0xFFF5C4D9),
          primary:
              const Color(0xFFE91E7A),
          secondary:
              const Color(0xFFFF4FA3),
          text:
              const Color(0xFF321321),
          textSecondary:
              const Color(0xFF713D5A),
          textMuted:
              const Color(0xFF9C6A83),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFD32F4F),
          onError:
              Colors.white,
        );

      case AppPalette.electricBlue:
        return _ThemeColors(
          background:
              const Color(0xFFF0FBFF),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFDFF7FF),
          border:
              const Color(0xFFB9E5F2),
          primary:
              const Color(0xFF0099CC),
          secondary:
              const Color(0xFF00B8E6),
          text:
              const Color(0xFF10242E),
          textSecondary:
              const Color(0xFF3F6470),
          textMuted:
              const Color(0xFF668C99),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFD32F4F),
          onError:
              Colors.white,
        );

      case AppPalette.golden:
        return _ThemeColors(
          background:
              const Color(0xFFFFFCF2),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFFFF4C9),
          border:
              const Color(0xFFEAD99B),
          primary:
              const Color(0xFFD99A00),
          secondary:
              const Color(0xFFEAB52D),
          text:
              const Color(0xFF332A12),
          textSecondary:
              const Color(0xFF66582F),
          textMuted:
              const Color(0xFF8F7D49),
          onPrimary:
              Colors.black,
          onSecondary:
              Colors.black,
          error:
              const Color(0xFFD84315),
          onError:
              Colors.white,
        );

      case AppPalette.cyberPurple:
        return _ThemeColors(
          background:
              const Color(0xFFF8F3FF),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFF0E5FF),
          border:
              const Color(0xFFDCC7F2),
          primary:
              const Color(0xFF7C3AED),
          secondary:
              const Color(0xFF9B5DE5),
          text:
              const Color(0xFF241332),
          textSecondary:
              const Color(0xFF5E4770),
          textMuted:
              const Color(0xFF856C98),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFD32F6B),
          onError:
              Colors.white,
        );

      case AppPalette.matrix:
        return _ThemeColors(
          background:
              const Color(0xFFF2FFF6),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFDDF5E5),
          border:
              const Color(0xFFB8DCC3),
          primary:
              const Color(0xFF00A854),
          secondary:
              const Color(0xFF22C55E),
          text:
              const Color(0xFF102418),
          textSecondary:
              const Color(0xFF3F614A),
          textMuted:
              const Color(0xFF668472),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFD32F2F),
          onError:
              Colors.white,
        );

      case AppPalette.ember:
        return _ThemeColors(
          background:
              const Color(0xFFFFF6F2),
          surface:
              Colors.white,
          surfaceVariant:
              const Color(0xFFFFE8DE),
          border:
              const Color(0xFFF0C9BA),
          primary:
              const Color(0xFFE64A19),
          secondary:
              const Color(0xFFF97316),
          text:
              const Color(0xFF321710),
          textSecondary:
              const Color(0xFF70483B),
          textMuted:
              const Color(0xFF996F60),
          onPrimary:
              Colors.white,
          onSecondary:
              Colors.white,
          error:
              const Color(0xFFD32F2F),
          onError:
              Colors.white,
        );
    }
  }
}

class _ThemeColors {
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color border;

  final Color primary;
  final Color secondary;

  final Color text;
  final Color textSecondary;
  final Color textMuted;

  final Color onPrimary;
  final Color onSecondary;

  final Color error;
  final Color onError;

  const _ThemeColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.primary,
    required this.secondary,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.onPrimary,
    required this.onSecondary,
    required this.error,
    required this.onError,
  });
}