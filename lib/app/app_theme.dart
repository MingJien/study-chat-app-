import 'package:flutter/material.dart';

/// Calm classroom palette and typography tokens shared by Light and Dark modes.
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static const double radiusSm = 10;
  static const double radiusMd = 12;
  static const double radiusLg = 14;
  static const double radiusXl = 18;

  static TextTheme _textTheme(ColorScheme colors) {
    return TextTheme(
      headlineMedium: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 24,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        height: 1.2,
        color: colors.onSurface,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        height: 1.25,
        color: colors.onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 19,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.25,
        color: colors.onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.3,
        color: colors.onSurface,
      ),
      titleSmall: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: colors.onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 15.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: colors.onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: colors.onSurface,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: colors.onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: colors.onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: colors.onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: colors.onSurfaceVariant,
      ),
    );
  }

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? _darkColorScheme : _lightColorScheme;
    final textTheme = _textTheme(colors);
    final cardBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final inputFill = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Barlow',
      colorScheme: colors,
      textTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 56,
        titleSpacing: 16,
        titleTextStyle: TextStyle(
          fontFamily: 'Barlow',
          fontSize: 23,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.35,
          height: 1.2,
          color: colors.onSurface,
        ),
        iconTheme: IconThemeData(color: colors.onSurface, size: 22),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        hintStyle: TextStyle(
          fontFamily: 'Barlow',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: colors.onSurfaceVariant,
        ),
        labelStyle: TextStyle(
          fontFamily: 'Barlow',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: colors.onSurfaceVariant,
        ),
        prefixIconColor: colors.onSurfaceVariant,
        suffixIconColor: colors.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: colors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: colors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outline),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: colors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: cardBg,
          foregroundColor: colors.onSurfaceVariant,
          selectedBackgroundColor: colors.primaryContainer,
          selectedForegroundColor: colors.onPrimaryContainer,
          side: BorderSide(color: colors.outline),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Barlow',
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: BorderSide(color: colors.outlineVariant, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
          side: BorderSide(color: colors.outlineVariant),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: colors.outline.withValues(alpha: 0.6),
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? colors.surfaceContainer : colors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(color: colors.outlineVariant),
        ),
        textStyle: textTheme.bodyMedium,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardBg,
        selectedColor: colors.primaryContainer,
        side: BorderSide(color: colors.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        labelStyle: textTheme.labelMedium!,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        backgroundColor: isDark
            ? const Color(0xFF23302B)
            : const Color(0xFF17211E),
        actionTextColor: isDark ? colors.primary : colors.inversePrimary,
        contentTextStyle: const TextStyle(
          fontFamily: 'Barlow',
          fontSize: 13.5,
          color: Color(0xFFFFFFFF),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
    );
  }

  static final ColorScheme _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF1B6B5A),
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFF165B4B),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFE6F2EE),
        onPrimaryContainer: const Color(0xFF0F382E),
        secondary: const Color(0xFF334155),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFEEF2F5),
        onSecondaryContainer: const Color(0xFF1E293B),
        tertiary: const Color(0xFFB45309),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFFFF4E5),
        onTertiaryContainer: const Color(0xFF5C2B06),
        surface: const Color(0xFFF8F9FA),
        onSurface: const Color(0xFF17211E),
        onSurfaceVariant: const Color(0xFF3E4A45),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFF0F4F2),
        surfaceContainerHigh: const Color(0xFFE5EEE9),
        outline: const Color(0xFF84948D),
        outlineVariant: const Color(0xFFE8ECEA),
      );

  static final ColorScheme _darkColorScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6DD6BD),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFF6DD6BD),
        onPrimary: const Color(0xFF10241F),
        primaryContainer: const Color(0xFF1F4037),
        onPrimaryContainer: const Color(0xFFC2F2E5),
        secondary: const Color(0xFF9CCBBB),
        onSecondary: const Color(0xFF10241F),
        secondaryContainer: const Color(0xFF23322B),
        onSecondaryContainer: const Color(0xFFD1E5DC),
        tertiary: const Color(0xFFABC8DC),
        onTertiary: const Color(0xFF1D3240),
        tertiaryContainer: const Color(0xFF263C49),
        onTertiaryContainer: const Color(0xFFD1E8F5),
        surface: const Color(0xFF121817),
        onSurface: const Color(0xFFE7EFEB),
        onSurfaceVariant: const Color(0xFFB4C3BC),
        surfaceContainerLowest: const Color(0xFF161D1B),
        surfaceContainerLow: const Color(0xFF1B2421),
        surfaceContainer: const Color(0xFF222D29),
        surfaceContainerHigh: const Color(0xFF2A3732),
        outline: const Color(0xFF6B8176),
        outlineVariant: const Color(0xFF31413A),
      );
}
