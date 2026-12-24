import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_button.dart';

/// Shows a themed centered Crypnote dialog.
Future<T?> showCrypnoteDialog<T>({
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
class CrypnoteDialog extends StatelessWidget {
  /// Creates a [CrypnoteDialog].
  const CrypnoteDialog({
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
    this.primaryVariant = CrypnoteButtonVariant.primary,
    this.isDanger = false,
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
  final CrypnoteButtonVariant primaryVariant;

  /// Whether to style as a destructive/danger dialog.
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final accent = isDanger ? AppColors.error : p.primaryOnSurface;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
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
                style: AppTypography.titleMedium.copyWith(color: p.textPrimary),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  style:
                      AppTypography.bodyMedium.copyWith(color: p.textSecondary),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: 16),
                content!,
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  if (secondaryLabel != null) ...[
                    Expanded(
                      child: CrypnoteButton(
                        label: secondaryLabel!,
                        variant: CrypnoteButtonVariant.secondary,
                        onPressed: onSecondary ??
                            () => Navigator.of(context).pop(false),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: CrypnoteButton(
                      label: primaryLabel,
                      variant: primaryVariant,
                      onPressed:
                          onPrimary ?? () => Navigator.of(context).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
