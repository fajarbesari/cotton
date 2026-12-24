import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed checkbox row.
class CrypnoteCheckbox extends StatelessWidget {
  /// Creates a [CrypnoteCheckbox].
  const CrypnoteCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.description,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final String label;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: value,
                onChanged: onChanged,
                activeColor: AppColors.primary,
                checkColor: AppColors.surface,
                side: BorderSide(color: p.border),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: AppTypography.bodyMedium.copyWith(
                          color: p.textPrimary, fontWeight: FontWeight.w500)),
                  if (description != null)
                    Text(description!,
                        style: AppTypography.caption
                            .copyWith(color: p.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
