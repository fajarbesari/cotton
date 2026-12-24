import 'package:flutter/material.dart';

import 'crypnote_theme_extension.dart';

/// Backward-compatible palette accessor.
///
/// Prefer [CrypnoteThemeExtension] for new code. This wrapper keeps the
/// existing `CrypnotePalette.of(context)` API used by components.
@immutable
class CrypnotePalette {
  const CrypnotePalette._(this._ext);

  final CrypnoteThemeExtension _ext;

  /// App background.
  Color get surface => _ext.surface;

  /// Dim/low container surface.
  Color get surfaceDim => _ext.surfaceContainerLow;

  /// Bright/elevated container surface.
  Color get surfaceBright => _ext.surfaceContainer;

  /// Default border.
  Color get border => _ext.border;

  /// Subtle border.
  Color get borderSubtle => _ext.borderSubtle;

  /// Primary text color.
  Color get textPrimary => _ext.textPrimary;

  /// Secondary text color.
  Color get textSecondary => _ext.textSecondary;

  /// Accent glow color.
  Color get glow => _ext.glow;

  /// Card shadow color.
  Color get shadow => _ext.shadow;

  /// Primary accent on surface.
  Color get primaryOnSurface => _ext.primaryOnSurface;

  /// Brand gradient.
  LinearGradient get gradient => _ext.gradient;

  /// Underlying extension.
  CrypnoteThemeExtension get extension => _ext;

  /// Dark palette.
  static final CrypnotePalette dark =
      CrypnotePalette._(CrypnoteThemeExtension.dark);

  /// Light palette.
  static final CrypnotePalette light =
      CrypnotePalette._(CrypnoteThemeExtension.light);

  /// Reads the active palette from context.
  static CrypnotePalette of(BuildContext context) {
    return CrypnotePalette._(CrypnoteThemeExtension.of(context));
  }
}
