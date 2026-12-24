import 'package:material_ui/material_ui.dart';

import 'cotton_colors.dart';

/// Theme extension carrying CottonUI semantic colors for light/dark modes.
///
/// Access via: `Theme.of(context).extension<CottonThemeExtension>()`
/// or the convenience getter [CottonThemeExtension.of].
@immutable
class CottonThemeExtension extends ThemeExtension<CottonThemeExtension> {
  /// Creates a [CottonThemeExtension].
  const CottonThemeExtension({
    required this.brightness,
    required this.surface,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerLowest,
    required this.surfaceDim,
    required this.primary,
    required this.primaryOnSurface,
    required this.gradient,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.borderSubtle,
    required this.glow,
    required this.shadow,
  });

  /// Current brightness.
  final Brightness brightness;

  /// Main background surface.
  final Color surface;

  /// Low container surface.
  final Color surfaceContainerLow;

  /// Container / elevated surface.
  final Color surfaceContainer;

  /// Lowest container surface (cards on light).
  final Color surfaceContainerLowest;

  /// Dim surface.
  final Color surfaceDim;

  /// Primary accent (neon cyan).
  final Color primary;

  /// Accent used for text/icons on surfaces (deep cyan on light for contrast).
  final Color primaryOnSurface;

  /// Brand gradient.
  final LinearGradient gradient;

  /// Primary text color.
  final Color textPrimary;

  /// Secondary text color.
  final Color textSecondary;

  /// Default border/divider.
  final Color border;

  /// Subtle border.
  final Color borderSubtle;

  /// Glow/shadow accent color.
  final Color glow;

  /// Card shadow color.
  final Color shadow;

  /// Dark mode extension.
  static final CottonThemeExtension dark = CottonThemeExtension(
    brightness: Brightness.dark,
    surface: CottonColors.darkSurface,
    surfaceContainerLow: CottonColors.darkSurfaceContainerLow,
    surfaceContainer: CottonColors.darkSurfaceContainer,
    surfaceContainerLowest: CottonColors.darkSurfaceContainerLow,
    surfaceDim: CottonColors.darkSurfaceContainer,
    primary: CottonColors.cyan,
    primaryOnSurface: CottonColors.cyan,
    gradient: CottonColors.darkGradient,
    textPrimary: CottonColors.darkTextPrimary,
    textSecondary: CottonColors.darkTextSecondary,
    border: CottonColors.darkBorder,
    borderSubtle: CottonColors.cyan.withValues(alpha: 0.25),
    glow: CottonColors.cyan.withValues(alpha: 0.15),
    shadow: Colors.black.withValues(alpha: 0.35),
  );

  /// Light mode extension.
  static final CottonThemeExtension light = CottonThemeExtension(
    brightness: Brightness.light,
    surface: CottonColors.lightSurface,
    surfaceContainerLow: CottonColors.lightSurfaceContainerLow,
    surfaceContainer: CottonColors.lightSurfaceDim,
    surfaceContainerLowest: CottonColors.lightSurfaceContainerLowest,
    surfaceDim: CottonColors.lightSurfaceDim,
    primary: CottonColors.cyan,
    primaryOnSurface: CottonColors.deepCyan,
    gradient: CottonColors.lightGradient,
    textPrimary: CottonColors.lightTextPrimary,
    textSecondary: CottonColors.lightTextSecondary,
    border: CottonColors.lightBorder,
    borderSubtle: CottonColors.lightBorder,
    glow: CottonColors.cyan.withValues(alpha: 0.18),
    shadow: Colors.black.withValues(alpha: 0.06),
  );

  /// Convenience accessor with dark fallback.
  static CottonThemeExtension of(BuildContext context) {
    return Theme.of(context).extension<CottonThemeExtension>() ?? dark;
  }

  bool get isDark => brightness == Brightness.dark;

  @override
  CottonThemeExtension copyWith({
    Brightness? brightness,
    Color? surface,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerLowest,
    Color? surfaceDim,
    Color? primary,
    Color? primaryOnSurface,
    LinearGradient? gradient,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? borderSubtle,
    Color? glow,
    Color? shadow,
  }) {
    return CottonThemeExtension(
      brightness: brightness ?? this.brightness,
      surface: surface ?? this.surface,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerLowest:
          surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceDim: surfaceDim ?? this.surfaceDim,
      primary: primary ?? this.primary,
      primaryOnSurface: primaryOnSurface ?? this.primaryOnSurface,
      gradient: gradient ?? this.gradient,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      glow: glow ?? this.glow,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  CottonThemeExtension lerp(
    ThemeExtension<CottonThemeExtension>? other,
    double t,
  ) {
    if (other is! CottonThemeExtension) return this;
    return CottonThemeExtension(
      brightness: t < 0.5 ? brightness : other.brightness,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceContainerLow:
          Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t) ??
              surfaceContainerLow,
      surfaceContainer:
          Color.lerp(surfaceContainer, other.surfaceContainer, t) ??
              surfaceContainer,
      surfaceContainerLowest: Color.lerp(
            surfaceContainerLowest,
            other.surfaceContainerLowest,
            t,
          ) ??
          surfaceContainerLowest,
      surfaceDim: Color.lerp(surfaceDim, other.surfaceDim, t) ?? surfaceDim,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryOnSurface:
          Color.lerp(primaryOnSurface, other.primaryOnSurface, t) ??
              primaryOnSurface,
      gradient: LinearGradient.lerp(gradient, other.gradient, t) ?? gradient,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      border: Color.lerp(border, other.border, t) ?? border,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      glow: Color.lerp(glow, other.glow, t) ?? glow,
      shadow: Color.lerp(shadow, other.shadow, t) ?? shadow,
    );
  }
}
