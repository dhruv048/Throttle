import 'package:flutter/material.dart';

class AppColors {
  static const background = Color(0xFFF8F9FB);
  static const foreground = Color(0xFF20232A);

  static const card = Color(0xFFFFFFFF);

  static const primary = Color(0xFFE36B24);
  static const primaryForeground = Color(0xFFFFFFFF);

  static const secondary = Color(0xFFF0F2F5);
  static const mutedForeground = Color(0xFF707784);

  static const accent = Color(0xFFFFF0E5);
  static const accentForeground = Color(0xFFB84B12);

  static const border = Color(0xFFE1E5EB);
  static const panel = Color(0xFFF1F3F6);
  static const grid = Color(0xFFD9DEE6);

  /// Errors, and destructive actions (Delete).
  static const danger = Color(0xFFC92A2A);

  /// Good news: a ride's start, a username that's free.
  static const success = Color(0xFF2F9E44);

  /// The dark ride screen (Record, while riding).
  static const night = Color(0xFF0E0F12);
  static const night2 = Color(0xFF1A1C21);
}

class AppTheme {
  static ThemeData light() {
    // Inter is bundled (pubspec fonts), every weight under one family.
    final inter = ThemeData(useMaterial3: true, fontFamily: 'Inter').textTheme;
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        surface: AppColors.background,
        primary: AppColors.primary,
        onPrimary: AppColors.primaryForeground,
        onSurface: AppColors.foreground,
        secondary: AppColors.secondary,
        outline: AppColors.border,
      ),
      // Material's text styles track body text out (0.25 to 0.5); Inter is
      // spaced for UI already, so every style sits at 0.
      textTheme: _untracked(inter.apply(
        bodyColor: AppColors.foreground,
        displayColor: AppColors.foreground,
      )),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
    );
  }
}

TextTheme _untracked(TextTheme t) {
  TextStyle? flat(TextStyle? s) => s?.copyWith(letterSpacing: 0);
  return t.copyWith(
    displayLarge: flat(t.displayLarge),
    displayMedium: flat(t.displayMedium),
    displaySmall: flat(t.displaySmall),
    headlineLarge: flat(t.headlineLarge),
    headlineMedium: flat(t.headlineMedium),
    headlineSmall: flat(t.headlineSmall),
    titleLarge: flat(t.titleLarge),
    titleMedium: flat(t.titleMedium),
    titleSmall: flat(t.titleSmall),
    bodyLarge: flat(t.bodyLarge),
    bodyMedium: flat(t.bodyMedium),
    bodySmall: flat(t.bodySmall),
    labelLarge: flat(t.labelLarge),
    labelMedium: flat(t.labelMedium),
    labelSmall: flat(t.labelSmall),
  );
}

/// Headings and big numbers, in Inter (bundled). Unless [weight] is given, large text
/// is bold and smaller text semibold; large text is also tracked in a
/// little, as Inter's display sizes want.
TextStyle displayStyle({
  double size = 34,
  Color? color,
  FontWeight? weight,
}) {
  return TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    color: color ?? AppColors.foreground,
    fontWeight: weight ?? (size >= 20 ? FontWeight.w700 : FontWeight.w600),
    letterSpacing: size >= 20 ? -0.02 * size : -0.01 * size,
    height: 1.1,
  );
}

TextStyle monoStyle({
  double size = 10,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double tracking = 1,
}) {
  // One family across the app: Inter, with tabular figures so numbers in
  // metadata line up.
  return TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    color: color ?? AppColors.mutedForeground,
    fontWeight: weight,
    letterSpacing: tracking == 0 ? 0 : tracking * 0.6,
    height: 1.3,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Small capitals labels (DISTANCE, MOTORCYCLE): Inter, a step heavier
/// than body text so they hold at 10 to 12 pt, lightly tracked.
TextStyle labelMono({double size = 10, Color? color}) {
  return TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    color: color ?? AppColors.mutedForeground,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    height: 1.3,
  );
}
