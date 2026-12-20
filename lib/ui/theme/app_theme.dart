import 'package:material_ui/material_ui.dart';

/// Material 3 dark Privacy-Lab theme and semantic risk palette for Know My Price.
class AppTheme {
  AppTheme._();

  // Core slate surfaces
  static const Color background = Color(0xFF0B1120);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceElevated = Color(0xFF1E293B);
  static const Color border = Color(0xFF293548);

  // Brand accents
  static const Color accentSky = Color(0xFF38BDF8);
  static const Color accentIndigo = Color(0xFF818CF8);
  static const Color accentViolet = Color(0xFFA78BFA);

  // Semantic risk colors
  static const Color riskLow = Color(0xFF10B981); // Emerald / Teal (< 40)
  static const Color riskMedium = Color(0xFFF59E0B); // Amber (40..69)
  static const Color riskHigh = Color(0xFFF43F5E); // Rose / Coral (>= 70)

  // Typography colors
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFFCBD5E1);
  static const Color textMuted = Color(0xFF94A3B8);

  /// Risk color helper: `< 40` emerald/teal, `40..69` amber, `>= 70` rose/coral.
  static Color riskColor(int score) {
    if (score >= 70) return riskHigh;
    if (score >= 40) return riskMedium;
    return riskLow;
  }

  static String riskLabel(int score) {
    if (score >= 70) return '高動態定價風險';
    if (score >= 40) return '中度動態定價風險';
    return '低動態定價風險';
  }

  static Color moduleColor(String sourceModule) {
    switch (sourceModule.toUpperCase()) {
      case 'A':
        return accentSky;
      case 'B':
        return accentViolet;
      case 'C':
        return riskMedium;
      default:
        return textSecondary;
    }
  }

  static String moduleLabel(String sourceModule) {
    switch (sourceModule.toUpperCase()) {
      case 'A':
        return '模組 A｜裝置訊號';
      case 'B':
        return '模組 B｜追蹤揭露';
      case 'C':
        return '模組 C｜巨頭資料檔';
      default:
        return '綜合訊號';
    }
  }

  static ThemeData darkTheme() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: accentSky,
      brightness: Brightness.dark,
      surface: surface,
    ).copyWith(
      primary: accentSky,
      onPrimary: const Color(0xFF04131E),
      secondary: accentIndigo,
      onSecondary: const Color(0xFF0B1026),
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerHighest: surfaceElevated,
      outline: border,
      error: riskHigh,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accentSky.withValues(alpha: 0.18),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accentSky : textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? accentSky : textMuted,
            size: 22,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceElevated,
        selectedColor: accentSky.withValues(alpha: 0.2),
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: textPrimary, fontSize: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accentSky,
          foregroundColor: const Color(0xFF04131E),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: border),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: border),
        ),
      ),
    );
  }
}
