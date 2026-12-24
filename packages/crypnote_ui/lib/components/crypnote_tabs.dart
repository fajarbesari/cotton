import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed tab/segmented control.
class CrypnoteTabs extends StatelessWidget {
  /// Creates [CrypnoteTabs].
  const CrypnoteTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < tabs.length; i++)
          InkWell(
            onTap: () => onChanged(i),
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: i == selectedIndex
                    ? AppColors.primary.withValues(alpha: 0.14)
                    : p.surfaceDim,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: i == selectedIndex
                        ? AppColors.primary.withValues(alpha: 0.35)
                        : p.borderSubtle),
              ),
              child: Text(
                tabs[i],
                style: AppTypography.caption.copyWith(
                  color:
                      i == selectedIndex ? AppColors.primary : p.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
