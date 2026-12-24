import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// Inline alert/banner for web pages.
class CrypnoteInlineAlert extends StatelessWidget {
  /// Creates a [CrypnoteInlineAlert].
  const CrypnoteInlineAlert({
    super.key,
    required this.message,
    this.title,
    this.type = CrypnoteInlineAlertType.info,
    this.onClose,
    this.action,
  });

  final String message;
  final String? title;
  final CrypnoteInlineAlertType type;
  final VoidCallback? onClose;
  final Widget? action;

  Color _color() {
    switch (type) {
      case CrypnoteInlineAlertType.success:
        return AppColors.success;
      case CrypnoteInlineAlertType.warning:
        return AppColors.warning;
      case CrypnoteInlineAlertType.error:
        return AppColors.error;
      case CrypnoteInlineAlertType.info:
        return AppColors.primary;
    }
  }

  IconData _icon() {
    switch (type) {
      case CrypnoteInlineAlertType.success:
        return Icons.check_circle_outline_rounded;
      case CrypnoteInlineAlertType.warning:
        return Icons.warning_amber_rounded;
      case CrypnoteInlineAlertType.error:
        return Icons.error_outline_rounded;
      case CrypnoteInlineAlertType.info:
        return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final color = _color();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_icon(), color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!,
                      style: AppTypography.titleMedium
                          .copyWith(color: p.textPrimary, fontSize: 14)),
                if (title != null) const SizedBox(height: 2),
                Text(message,
                    style: AppTypography.bodyMedium
                        .copyWith(color: p.textSecondary, fontSize: 13)),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  action!,
                ],
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

/// Alert types.
enum CrypnoteInlineAlertType { info, success, warning, error }
