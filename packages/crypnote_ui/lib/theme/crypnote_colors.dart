import 'package:flutter/material.dart';

/// CrypnoteUI color tokens for dark and light modes.
///
/// Use [CrypnoteColors.dark] / [CrypnoteColors.light] for raw tokens, or
/// prefer [CrypnoteThemeExtension] via `Theme.of(context)` inside widgets.
abstract final class CrypnoteColors {
  // ---------------------------------------------------------------------------
  // Dark mode
  // ---------------------------------------------------------------------------
  static const Color darkSurface = Color(0xFF031427);
  static const Color darkSurfaceContainerLow = Color(0xFF0B1C30);
  static const Color darkSurfaceContainer = Color(0xFF2A3A4F);
  static const Color darkPrimary = Color(0xFF00F0FF);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF2A3A4F);

  // ---------------------------------------------------------------------------
  // Light mode
  // ---------------------------------------------------------------------------
  static const Color lightSurface = Color(0xFFF7F9FB);
  static const Color lightSurfaceContainerLow = Color(0xFFF2F4F6);
  static const Color lightSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceDim = Color(0xFFD8DADC);
  static const Color lightPrimaryAccent = Color(0xFF00F0FF);
  static const Color lightPrimaryDeep = Color(0xFF0891B2);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightBorder = Color(0xFFE2E8F0);

  // ---------------------------------------------------------------------------
  // Shared semantic / brand
  // ---------------------------------------------------------------------------
  static const Color cyan = Color(0xFF00F0FF);
  static const Color emerald = Color(0xFF10B981);
  static const Color deepCyan = Color(0xFF0891B2);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  /// Dark gradient accent (Cyan -> Emerald).
  static const LinearGradient darkGradient = LinearGradient(
    colors: [Color(0xFF00F0FF), Color(0xFF10B981)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Light gradient accent (Deep Cyan -> Emerald) for stronger contrast.
  static const LinearGradient lightGradient = LinearGradient(
    colors: [Color(0xFF0891B2), Color(0xFF10B981)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
