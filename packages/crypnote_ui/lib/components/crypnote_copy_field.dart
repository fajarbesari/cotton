import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_toast.dart';

/// A read/copy field for addresses, ciphertext, or API keys.
class CrypnoteCopyField extends StatelessWidget {
  /// Creates a [CrypnoteCopyField].
  const CrypnoteCopyField({
    super.key,
    required this.value,
    this.label,
    this.masked = false,
    this.showToast = true,
  });

  final String value;
  final String? label;
  final bool masked;
  final bool showToast;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final display = masked && value.length > 8
        ? '${value.substring(0, 4)}••••${value.substring(value.length - 4)}'
        : value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!,
              style: AppTypography.caption.copyWith(
                  color: p.textSecondary, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  display,
                  style: AppTypography.bodyMedium
                      .copyWith(color: p.textPrimary, fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: 'Copy',
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (showToast && context.mounted) {
                    CrypnoteInteractiveToast.show(context,
                        message: 'Copied to clipboard',
                        type: CrypnoteToastType.success);
                  }
                },
                icon: const Icon(Icons.copy_rounded,
                    size: 18, color: AppColors.primary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
