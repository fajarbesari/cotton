import 'package:material_ui/material_ui.dart';

/// Centralized brand/semantic color tokens for CottonUI.
///
/// For theme-adaptive surface/text/border colors use
/// [CottonThemeExtension] / [CottonPalette] via `Theme.of(context)`.
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Dark surfaces (legacy tokens / spec dark)
  // ---------------------------------------------------------------------------
  static const Color surface = Color(0xFF031427);
  static const Color surfaceDim = Color(0xFF0B1C30);
  static const Color surfaceBright = Color(0xFF2A3A4F);

  // ---------------------------------------------------------------------------
  // Light surfaces (spec light)
  // ---------------------------------------------------------------------------
  static const Color lightSurface = Color(0xFFF7F9FB);
  static const Color lightSurfaceContainerLow = Color(0xFFF2F4F6);
  static const Color lightSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceDim = Color(0xFFD8DADC);

  // ---------------------------------------------------------------------------
  // Brand / accent
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF00F0FF);
  static const Color accentEmerald = Color(0xFF10B981);
  static const Color deepCyan = Color(0xFF0891B2);

  /// Primary brand gradient (Cyan -> Emerald) for dark mode.
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF00F0FF), Color(0xFF10B981)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Horizontal primary gradient.
  static const LinearGradient primaryGradientHorizontal = LinearGradient(
    colors: [Color(0xFF00F0FF), Color(0xFF10B981)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  /// Light-mode gradient (Deep Cyan -> Emerald) for stronger contrast.
  static const LinearGradient lightGradient = LinearGradient(
    colors: [Color(0xFF0891B2), Color(0xFF10B981)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ---------------------------------------------------------------------------
  // Typography (legacy defaults)
  // ---------------------------------------------------------------------------
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF94A3B8);

  // ---------------------------------------------------------------------------
  // Semantic
  // ---------------------------------------------------------------------------
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  // ---------------------------------------------------------------------------
  // Borders & overlays
  // ---------------------------------------------------------------------------
  static const Color border = Color(0xFF2A3A4F);
  static const Color borderFocus = primary;
  static Color borderCyanSubtle = primary.withValues(alpha: 0.25);
  static Color glowCyan = primary.withValues(alpha: 0.15);
  static Color disabled = const Color(0xFF94A3B8).withValues(alpha: 0.35);
}
