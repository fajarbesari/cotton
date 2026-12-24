import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_typography.dart';
import 'crypnote_theme_extension.dart';

/// Provides CrypnoteUI [ThemeData] for light and dark modes.
abstract final class CrypnoteTheme {
  /// Dark theme (Deep Navy + neon cyan).
  static ThemeData get dark => _build(CrypnoteThemeExtension.dark);

  /// Light theme (Clean white + deep cyan accents).
  static ThemeData get light => _build(CrypnoteThemeExtension.light);

  static ThemeData _build(CrypnoteThemeExtension ext) {
    final isDark = ext.isDark;
    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final textTheme = GoogleFonts.spaceGroteskTextTheme(
      AppTypography.textTheme,
    ).apply(
      bodyColor: ext.textPrimary,
      displayColor: ext.textPrimary,
    );

    return base.copyWith(
      scaffoldBackgroundColor: ext.surface,
      canvasColor: ext.surface,
      colorScheme:
          (isDark ? const ColorScheme.dark() : const ColorScheme.light())
              .copyWith(
        primary: ext.primaryOnSurface,
        secondary: AppColors.accentEmerald,
        surface: ext.surface,
        error: AppColors.error,
        onPrimary: isDark ? AppColors.surface : Colors.white,
        onSecondary: isDark ? AppColors.surface : Colors.white,
        onSurface: ext.textPrimary,
        onError: Colors.white,
      ),
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ext.textPrimary,
        centerTitle: true,
      ),
      dividerColor: ext.border,
      iconTheme: IconThemeData(color: ext.textPrimary, size: 22),
      splashColor: AppColors.primary.withValues(alpha: 0.08),
      highlightColor: AppColors.primary.withValues(alpha: 0.06),
      extensions: <ThemeExtension<dynamic>>[ext],
    );
  }
}
