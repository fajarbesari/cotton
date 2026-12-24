import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Visual variants supported by [CrypnoteButton].
enum CrypnoteButtonVariant {
  /// Filled button with the Crypnote cyan-to-emerald gradient.
  primary,

  /// Transparent button with a neon cyan outline.
  secondary,

  /// Minimal text-only button.
  text,
}

/// A branded Crypnote button with primary, secondary, and text variants.
///
/// Supports a loading state, optional leading icon, and full-width layout.
class CrypnoteButton extends StatelessWidget {
  /// Creates a [CrypnoteButton].
  const CrypnoteButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = CrypnoteButtonVariant.primary,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.height = 52,
    this.borderRadius = 12,
  });

  /// The button label.
  final String label;

  /// Called when the button is tapped. If null or [isLoading] is true,
  /// the button is disabled.
  final VoidCallback? onPressed;

  /// The visual variant.
  final CrypnoteButtonVariant variant;

  /// Whether to show a loading indicator and block interaction.
  final bool isLoading;

  /// Optional leading icon.
  final IconData? icon;

  /// Whether the button should expand to the maximum available width.
  final bool expand;

  /// Button height.
  final double height;

  /// Corner radius.
  final double borderRadius;

  bool get _enabled => onPressed != null && !isLoading;

  @override
  Widget build(BuildContext context) {
    final child = _buildContent();

    final button = switch (variant) {
      CrypnoteButtonVariant.primary => _buildPrimary(child),
      CrypnoteButtonVariant.secondary => _buildSecondary(child),
      CrypnoteButtonVariant.text => _buildText(child),
    };

    if (expand) {
      return SizedBox(width: double.infinity, height: height, child: button);
    }
    return SizedBox(height: height, child: button);
  }

  Widget _buildContent() {
    final Color contentColor = switch (variant) {
      CrypnoteButtonVariant.primary => AppColors.surface,
      CrypnoteButtonVariant.secondary => AppColors.primary,
      CrypnoteButtonVariant.text => AppColors.primary,
    };

    if (isLoading) {
      return SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          valueColor: AlwaysStoppedAnimation<Color>(contentColor),
        ),
      );
    }

    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.titleMedium.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: contentColor,
      ),
    );

    if (icon == null) return text;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20, color: contentColor),
        const SizedBox(width: 10),
        Flexible(child: text),
      ],
    );
  }

  Widget _buildPrimary(Widget child) {
    final radius = BorderRadius.circular(borderRadius);

    return Opacity(
      opacity: _enabled ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradientHorizontal,
          borderRadius: radius,
          boxShadow: _enabled
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _enabled ? onPressed : null,
            borderRadius: radius,
            splashColor: AppColors.surface.withValues(alpha: 0.12),
            highlightColor: AppColors.surface.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondary(Widget child) {
    final radius = BorderRadius.circular(borderRadius);

    return Opacity(
      opacity: _enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.9),
            width: 1.2,
          ),
        ),
        child: InkWell(
          onTap: _enabled ? onPressed : null,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.10),
          highlightColor: AppColors.primary.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }

  Widget _buildText(Widget child) {
    final radius = BorderRadius.circular(borderRadius);

    return Opacity(
      opacity: _enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _enabled ? onPressed : null,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.10),
          highlightColor: AppColors.primary.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
