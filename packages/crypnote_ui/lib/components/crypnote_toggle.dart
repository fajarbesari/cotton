import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/crypnote_palette.dart';

/// A themed toggle switch for security settings (e.g. biometric unlock).
class CrypnoteToggle extends StatelessWidget {
  /// Creates a [CrypnoteToggle].
  const CrypnoteToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.enabled = true,
  });

  /// Current value.
  final bool value;

  /// Called when toggled.
  final ValueChanged<bool>? onChanged;

  /// Optional label.
  final String? label;

  /// Optional description.
  final String? description;

  /// Whether the control is enabled.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final trackColor =
        value ? AppColors.primary.withValues(alpha: 0.35) : p.surfaceBright;
    final thumbColor = value ? AppColors.primary : p.textSecondary;

    final toggle = Semantics(
      toggled: value,
      label: label,
      child: GestureDetector(
        onTap: enabled && onChanged != null ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 52,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: trackColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color:
                  value ? AppColors.primary.withValues(alpha: 0.6) : p.border,
            ),
            boxShadow: value
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      blurRadius: 10,
                    )
                  ]
                : const [],
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: thumbColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (label == null && description == null) return toggle;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label != null)
                  Text(
                    label!,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    description!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: p.textSecondary,
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          toggle,
        ],
      ),
    );
  }
}
