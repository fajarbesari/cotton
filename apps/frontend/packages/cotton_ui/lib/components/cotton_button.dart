import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Visual variants supported by [CottonButton].
enum CottonButtonVariant {
  /// Filled button with the Cotton cyan-to-emerald gradient.
  primary,

  /// Transparent button with a neon cyan outline.
  secondary,

  /// Minimal text-only button.
  text,
}

/// A branded Cotton button with primary, secondary, and text variants.
///
/// Supports a loading state, optional leading icon, and full-width layout.
class CottonButton extends StatelessWidget {
  /// Creates a [CottonButton].
  const CottonButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = CottonButtonVariant.primary,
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
  final CottonButtonVariant variant;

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

  static const double _iconSize = 20;
  static const double _iconGap = 10;

  double get _sidePadding => variant == CottonButtonVariant.text ? 16 : 24;

  TextStyle get _labelStyle => AppTypography.titleMedium.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      );

  /// The width at which the whole label is visible, at the current text size.
  double naturalWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(_labelStyle),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    final iconWidth = icon == null ? 0 : _iconSize + _iconGap;
    // Rounded up, so the label is not cut off by a fraction of a pixel.
    return (width + iconWidth + _sidePadding * 2).ceilToDouble();
  }

  bool get _enabled => onPressed != null && !isLoading;

  @override
  Widget build(BuildContext context) {
    final child = _buildContent();

    // Its own node, so screen readers do not merge it into the text around it.
    final button = Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      child: switch (variant) {
        CottonButtonVariant.primary => _buildPrimary(child),
        CottonButtonVariant.secondary => _buildSecondary(child),
        CottonButtonVariant.text => _buildText(child),
      },
    );

    if (expand) {
      return SizedBox(width: double.infinity, height: height, child: button);
    }
    return SizedBox(height: height, child: button);
  }

  Widget _buildContent() {
    final Color contentColor = switch (variant) {
      CottonButtonVariant.primary => AppColors.surface,
      CottonButtonVariant.secondary => AppColors.primary,
      CottonButtonVariant.text => AppColors.primary,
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

    // Shrinks rather than cuts off: a button must say all of what it does.
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: _labelStyle.copyWith(color: contentColor),
      ),
    );

    if (icon == null) return text;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: _iconSize, color: contentColor),
        const SizedBox(width: _iconGap),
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
              padding: EdgeInsets.symmetric(horizontal: _sidePadding),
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
            padding: EdgeInsets.symmetric(horizontal: _sidePadding),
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
            padding: EdgeInsets.symmetric(horizontal: _sidePadding),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
