import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';
import 'cotton_button.dart';
import 'cotton_button_pair.dart';

/// Shows a themed centered Cotton dialog.
Future<T?> showCottonDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: builder,
  );
}

/// A themed centered dialog for confirmations, alerts, and security actions.
class CottonDialog extends StatelessWidget {
  /// Creates a [CottonDialog].
  const CottonDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.iconColor,
    this.primaryLabel = 'Confirm',
    this.secondaryLabel,
    this.onPrimary,
    this.onSecondary,
    this.primaryVariant = CottonButtonVariant.primary,
    this.isDanger = false,
    this.maxWidth = 420,
  });

  /// Dialog title.
  final String title;

  /// Optional message text.
  final String? message;

  /// Optional custom content.
  final Widget? content;

  /// Optional leading icon.
  final IconData? icon;

  /// Icon color override.
  final Color? iconColor;

  /// Primary action label.
  final String primaryLabel;

  /// Secondary action label. Hidden when null.
  final String? secondaryLabel;

  /// Primary action callback. Defaults to popping with `true`.
  final VoidCallback? onPrimary;

  /// Secondary action callback. Defaults to popping with `false`.
  final VoidCallback? onSecondary;

  /// Primary button variant.
  final CottonButtonVariant primaryVariant;

  /// Whether to style as a destructive/danger dialog.
  final bool isDanger;

  /// Maximum dialog width.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final accent = isDanger ? AppColors.error : p.primaryOnSurface;

    // Next to the keyboard of a small phone the icon would push the content out
    // of view.
    final media = MediaQuery.of(context);
    final showIcon =
        icon != null && media.size.height - media.viewInsets.bottom >= 400;

    final primary = CottonButton(
      label: primaryLabel,
      variant: primaryVariant,
      expand: true,
      onPressed: onPrimary ?? () => Navigator.of(context).pop(true),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          // Scrolls when the keyboard or large text leaves too little room.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showIcon) ...[
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: 0.22)),
                    ),
                    child: Icon(icon, color: iconColor ?? accent, size: 22),
                  ),
                  const SizedBox(height: 14),
                ],
                Text(
                  title,
                  style:
                      AppTypography.titleMedium.copyWith(color: p.textPrimary),
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    style: AppTypography.bodyMedium
                        .copyWith(color: p.textSecondary),
                  ),
                ],
                if (content != null) ...[
                  const SizedBox(height: 16),
                  content!,
                ],
                const SizedBox(height: 20),
                if (secondaryLabel == null)
                  primary
                else
                  CottonButtonPair(
                    secondary: CottonButton(
                      label: secondaryLabel!,
                      variant: CottonButtonVariant.secondary,
                      onPressed: onSecondary ??
                          () => Navigator.of(context).pop(false),
                    ),
                    primary: primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
