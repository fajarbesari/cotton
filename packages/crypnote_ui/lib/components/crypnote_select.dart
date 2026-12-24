import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed dropdown/select field.
class CrypnoteSelect<T> extends StatelessWidget {
  /// Creates a [CrypnoteSelect].
  const CrypnoteSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.hintText,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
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
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          dropdownColor: p.surfaceDim,
          style: AppTypography.bodyMedium.copyWith(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle:
                AppTypography.bodyMedium.copyWith(color: p.textSecondary),
            filled: true,
            fillColor: p.surfaceDim,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: p.border)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.4)),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: p.border)),
          ),
        ),
      ],
    );
  }
}
