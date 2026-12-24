import 'package:flutter/material.dart';

import 'crypnote_colors.dart';

/// Theme extension carrying CrypnoteUI semantic colors for light/dark modes.
///
/// Access via: `Theme.of(context).extension<CrypnoteThemeExtension>()`
/// or the convenience getter [CrypnoteThemeExtension.of].
@immutable
class CrypnoteThemeExtension extends ThemeExtension<CrypnoteThemeExtension> {
  /// Creates a [CrypnoteThemeExtension].
  const CrypnoteThemeExtension({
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
  static final CrypnoteThemeExtension dark = CrypnoteThemeExtension(
    brightness: Brightness.dark,
    surface: CrypnoteColors.darkSurface,
    surfaceContainerLow: CrypnoteColors.darkSurfaceContainerLow,
    surfaceContainer: CrypnoteColors.darkSurfaceContainer,
    surfaceContainerLowest: CrypnoteColors.darkSurfaceContainerLow,
    surfaceDim: CrypnoteColors.darkSurfaceContainer,
    primary: CrypnoteColors.cyan,
    primaryOnSurface: CrypnoteColors.cyan,
    gradient: CrypnoteColors.darkGradient,
    textPrimary: CrypnoteColors.darkTextPrimary,
    textSecondary: CrypnoteColors.darkTextSecondary,
    border: CrypnoteColors.darkBorder,
    borderSubtle: CrypnoteColors.cyan.withValues(alpha: 0.25),
    glow: CrypnoteColors.cyan.withValues(alpha: 0.15),
    shadow: Colors.black.withValues(alpha: 0.35),
  );

  /// Light mode extension.
  static final CrypnoteThemeExtension light = CrypnoteThemeExtension(
    brightness: Brightness.light,
    surface: CrypnoteColors.lightSurface,
    surfaceContainerLow: CrypnoteColors.lightSurfaceContainerLow,
    surfaceContainer: CrypnoteColors.lightSurfaceDim,
    surfaceContainerLowest: CrypnoteColors.lightSurfaceContainerLowest,
    surfaceDim: CrypnoteColors.lightSurfaceDim,
    primary: CrypnoteColors.cyan,
    primaryOnSurface: CrypnoteColors.deepCyan,
    gradient: CrypnoteColors.lightGradient,
    textPrimary: CrypnoteColors.lightTextPrimary,
    textSecondary: CrypnoteColors.lightTextSecondary,
    border: CrypnoteColors.lightBorder,
    borderSubtle: CrypnoteColors.lightBorder,
    glow: CrypnoteColors.cyan.withValues(alpha: 0.18),
    shadow: Colors.black.withValues(alpha: 0.06),
  );

  /// Convenience accessor with dark fallback.
  static CrypnoteThemeExtension of(BuildContext context) {
    return Theme.of(context).extension<CrypnoteThemeExtension>() ?? dark;
  }

  bool get isDark => brightness == Brightness.dark;

  @override
  CrypnoteThemeExtension copyWith({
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
    return CrypnoteThemeExtension(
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
  CrypnoteThemeExtension lerp(
    ThemeExtension<CrypnoteThemeExtension>? other,
    double t,
  ) {
    if (other is! CrypnoteThemeExtension) return this;
    return CrypnoteThemeExtension(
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
