import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// Simple pagination control for web tables/lists.
class CrypnotePagination extends StatelessWidget {
  /// Creates a [CrypnotePagination].
  const CrypnotePagination({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    Widget navBtn(IconData icon, bool enabled, VoidCallback onTap) {
      return InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Icon(icon,
              size: 18,
              color: enabled
                  ? p.textPrimary
                  : p.textSecondary.withValues(alpha: 0.4)),
        ),
      );
    }

    final pages = <int>{
      1,
      totalPages,
      currentPage - 1,
      currentPage,
      currentPage + 1
    }.where((e) => e >= 1 && e <= totalPages).toList()
      ..sort();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        navBtn(Icons.chevron_left_rounded, currentPage > 1,
            () => onPageChanged(currentPage - 1)),
        const SizedBox(width: 8),
        for (final page in pages)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              onTap: () => onPageChanged(page),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                constraints: const BoxConstraints(minWidth: 36),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: page == currentPage
                      ? AppColors.primary.withValues(alpha: 0.14)
                      : p.surfaceDim,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: page == currentPage
                          ? AppColors.primary.withValues(alpha: 0.35)
                          : p.borderSubtle),
                ),
                child: Center(
                  child: Text(
                    '$page',
                    style: AppTypography.caption.copyWith(
                      color: page == currentPage
                          ? AppColors.primary
                          : p.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(width: 8),
        navBtn(Icons.chevron_right_rounded, currentPage < totalPages,
            () => onPageChanged(currentPage + 1)),
      ],
    );
  }
}
