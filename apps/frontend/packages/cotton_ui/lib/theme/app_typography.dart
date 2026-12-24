import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography tokens for the CottonUI design system.
///
/// Uses the Space Grotesk typeface to match the secure, modern crypto brand.
abstract final class AppTypography {
  static const String _fontFamily = 'Space Grotesk';

  /// The font family name used by the design system.
  static String get fontFamily => _fontFamily;

  /// Headline Large - 32px, Bold, tracking -0.5.
  static TextStyle get headlineLarge => GoogleFonts.spaceGrotesk(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.2,
        color: AppColors.textPrimary,
      );

  /// Title Medium - 18px, SemiBold.
  static TextStyle get titleMedium => GoogleFonts.spaceGrotesk(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        height: 1.3,
        color: AppColors.textPrimary,
      );

  /// Body Medium - 14px, Regular, height 1.5.
  static TextStyle get bodyMedium => GoogleFonts.spaceGrotesk(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        height: 1.5,
        color: AppColors.textPrimary,
      );

  /// Caption / Label - 12px, Medium, letter spacing +0.5.
  static TextStyle get caption => GoogleFonts.spaceGrotesk(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
        height: 1.4,
        color: AppColors.textSecondary,
      );

  /// A convenience [TextTheme] wired to the Cotton type scale.
  static TextTheme get textTheme => TextTheme(
        headlineLarge: headlineLarge,
        titleMedium: titleMedium,
        bodyMedium: bodyMedium,
        labelMedium: caption,
        bodySmall: caption,
      );
}
