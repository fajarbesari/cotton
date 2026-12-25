import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_typography.dart';
import 'cotton_theme_extension.dart';

/// Provides CottonUI [ThemeData] for light and dark modes.
abstract final class CottonTheme {
  /// Dark theme (Deep Navy + neon cyan).
  static ThemeData get dark => _build(CottonThemeExtension.dark);

  /// Light theme (Clean white + deep cyan accents).
  static ThemeData get light => _build(CottonThemeExtension.light);

  static ThemeData _build(CottonThemeExtension ext) {
    final isDark = ext.isDark;
    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final textTheme = base.textTheme.merge(AppTypography.textTheme).apply(
      bodyColor: ext.textPrimary,
      displayColor: ext.textPrimary,
    );

    final scheme =
        (isDark ? const ColorScheme.dark() : const ColorScheme.light())
            .copyWith(
      primary: ext.primaryOnSurface,
      secondary: AppColors.accentEmerald,
      surface: ext.surface,
      error: AppColors.error,
      onPrimary: isDark ? AppColors.surface : Colors.white,
      onSecondary: isDark ? AppColors.surface : Colors.white,
      onSurface: ext.textPrimary,
      onSurfaceVariant: ext.textSecondary,
      onError: Colors.white,
      outline: ext.border,
      outlineVariant: ext.borderSubtle,
      surfaceContainerLowest: ext.surfaceContainerLowest,
      surfaceContainerLow: ext.surfaceContainerLow,
      surfaceContainer: ext.surfaceContainer,
      surfaceContainerHigh: ext.surfaceContainer,
      surfaceContainerHighest: ext.surfaceContainer,
    );

    return base.copyWith(
      scaffoldBackgroundColor: ext.surface,
      canvasColor: ext.surface,
      cardColor: ext.surface,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: ext.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ext.textPrimary,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
      ),
      dividerColor: ext.border,
      dividerTheme: DividerThemeData(color: ext.borderSubtle, space: 1),
      iconTheme: IconThemeData(color: ext.textPrimary, size: 22),
      listTileTheme: ListTileThemeData(
        textColor: ext.textPrimary,
        iconColor: ext.textSecondary,
        subtitleTextStyle:
            AppTypography.caption.copyWith(color: ext.textSecondary),
        titleTextStyle:
            AppTypography.bodyMedium.copyWith(color: ext.textPrimary),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      ),
      splashColor: AppColors.primary.withValues(alpha: 0.08),
      highlightColor: AppColors.primary.withValues(alpha: 0.06),
      extensions: <ThemeExtension<dynamic>>[ext],
    );
  }
}
