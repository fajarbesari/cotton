import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/crypnote_palette.dart';

/// A modular Crypnote surface card with a subtle border and themed background.
///
/// Supports optional [header], [child] content, and [footer] action sections.
/// The card can also be made interactive with [onTap].
class CrypnoteCard extends StatelessWidget {
  /// Creates a [CrypnoteCard].
  const CrypnoteCard({
    super.key,
    this.header,
    this.child,
    this.footer,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 16,
    this.showBorder = true,
    this.glow = false,
  });

  /// Optional header widget displayed at the top of the card.
  final Widget? header;

  /// Main content of the card.
  final Widget? child;

  /// Optional footer widget, typically used for actions.
  final Widget? footer;

  /// Inner padding applied around the card sections.
  final EdgeInsetsGeometry padding;

  /// Called when the card is tapped.
  final VoidCallback? onTap;

  /// Border color override. Defaults to a subtle themed border.
  final Color? borderColor;

  /// Card background color. Defaults to the theme's dim surface.
  final Color? backgroundColor;

  /// Corner radius.
  final double borderRadius;

  /// Whether to render the border.
  final bool showBorder;

  /// Whether to render a soft cyan glow around the card.
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final radius = BorderRadius.circular(borderRadius);
    final resolvedBorderColor = borderColor ?? p.borderSubtle;
    final resolvedBackground = backgroundColor ?? p.surfaceDim;

    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header != null) ...[
            header!,
            if (child != null || footer != null) const SizedBox(height: 14),
          ],
          if (child != null) child!,
          if (footer != null) ...[
            if (child != null || header != null) const SizedBox(height: 16),
            footer!,
          ],
        ],
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: resolvedBackground,
        borderRadius: radius,
        border: showBorder
            ? Border.all(color: resolvedBorderColor, width: 1)
            : null,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  blurRadius: 24,
                  spreadRadius: 0,
                  offset: const Offset(0, 8),
                ),
              ]
            : const [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          highlightColor: AppColors.primary.withValues(alpha: 0.04),
          child: content,
        ),
      ),
    );
  }
}
