import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A breadcrumb item.
class CrypnoteBreadcrumb {
  const CrypnoteBreadcrumb({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;
}

/// Breadcrumb navigation for web/desktop pages.
class CrypnoteBreadcrumbs extends StatelessWidget {
  /// Creates [CrypnoteBreadcrumbs].
  const CrypnoteBreadcrumbs({super.key, required this.items});

  final List<CrypnoteBreadcrumb> items;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          InkWell(
            onTap: items[i].onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                items[i].label,
                style: AppTypography.caption.copyWith(
                  color:
                      i == items.length - 1 ? p.textPrimary : p.textSecondary,
                  fontWeight:
                      i == items.length - 1 ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
          if (i < items.length - 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.chevron_right_rounded,
                  size: 16, color: p.textSecondary),
            ),
        ],
      ],
    );
  }
}
