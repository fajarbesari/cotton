import 'package:material_ui/material_ui.dart';

import 'cotton_theme_extension.dart';

/// Backward-compatible palette accessor.
///
/// Prefer [CottonThemeExtension] for new code. This wrapper keeps the
/// existing `CottonPalette.of(context)` API used by components.
@immutable
class CottonPalette {
  const CottonPalette._(this._ext);

  final CottonThemeExtension _ext;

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
  CottonThemeExtension get extension => _ext;

  /// Dark palette.
  static final CottonPalette dark =
      CottonPalette._(CottonThemeExtension.dark);

  /// Light palette.
  static final CottonPalette light =
      CottonPalette._(CottonThemeExtension.light);

  /// Reads the active palette from context.
  static CottonPalette of(BuildContext context) {
    return CottonPalette._(CottonThemeExtension.of(context));
  }
}
