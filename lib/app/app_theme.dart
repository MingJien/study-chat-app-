import 'package:flutter/material.dart';

/// Calm classroom palette shared by Light and Dark modes.
abstract final class AppTheme {
  /// Fast `ease-out` curve shared across NativeCook-inspired UI micro-transitions.
  static const Duration motionDuration = Duration(milliseconds: 200);
  static const Curve motionCurve = Cubic(0.23, 1, 0.32, 1);

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static Color capsuleBarBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF1B2421)
      : const Color(0xFFFFFFFF);

  static Color capsuleActiveBackground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF6DD6BD)
      : const Color(0xFF185E4F);

  static Color capsuleActiveForeground(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFF10241F)
      : const Color(0xFFFFFFFF);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? _darkColorScheme : _lightColorScheme;

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Barlow',
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Barlow',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
        iconTheme: IconThemeData(color: colors.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? const Color(0xFF1B2421)
            : const Color(0xFF202826),
        contentTextStyle: const TextStyle(
          fontFamily: 'Barlow',
          color: Color(0xFFFFFFFF),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static final ColorScheme _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF1B6B5A),
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFF185E4F),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFD8EAE0),
        onPrimaryContainer: const Color(0xFF0F382E),
        secondary: const Color(0xFF334155),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFEEF2F6),
        onSecondaryContainer: const Color(0xFF1E293B),
        tertiary: const Color(0xFFB45309),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFFFF4E5),
        onTertiaryContainer: const Color(0xFF5C2B06),
        surface: const Color(0xFFF7F8F7),
        onSurface: const Color(0xFF202826),
        onSurfaceVariant: const Color(0xFF5C6663),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFEDF2EC),
        surfaceContainerHigh: const Color(0xFFE5EEE7),
        outline: const Color(0xFFB8C9C1),
        outlineVariant: const Color(0xFFE5E8E6),
      );

  static final ColorScheme _darkColorScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6DD6BD),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFF6DD6BD),
        onPrimary: const Color(0xFF10241F),
        primaryContainer: const Color(0xFF24473E),
        onPrimaryContainer: const Color(0xFFB5EBDD),
        secondary: const Color(0xFF9CCBBB),
        onSecondary: const Color(0xFF10241F),
        secondaryContainer: const Color(0xFF273830),
        onSecondaryContainer: const Color(0xFFD1E5DC),
        tertiary: const Color(0xFFABC8DC),
        onTertiary: const Color(0xFF1D3240),
        tertiaryContainer: const Color(0xFF263C49),
        onTertiaryContainer: const Color(0xFFD1E8F5),
        surface: const Color(0xFF121817),
        onSurface: const Color(0xFFE7EFEB),
        onSurfaceVariant: const Color(0xFFA8B8B1),
        surfaceContainerLowest: const Color(0xFF101615),
        surfaceContainerLow: const Color(0xFF1B2421),
        surfaceContainer: const Color(0xFF222D29),
        surfaceContainerHigh: const Color(0xFF2A3732),
        outline: const Color(0xFF60746A),
        outlineVariant: const Color(0xFF31413A),
      );
}
