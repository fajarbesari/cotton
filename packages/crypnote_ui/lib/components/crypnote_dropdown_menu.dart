import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed popup menu / dropdown.
class CrypnoteDropdownMenu<T> extends StatelessWidget {
  /// Creates a [CrypnoteDropdownMenu].
  const CrypnoteDropdownMenu({
    super.key,
    required this.items,
    required this.onSelected,
    required this.child,
  });

  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return PopupMenuButton<T>(
      tooltip: '',
      color: p.surfaceDim,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.borderSubtle),
      ),
      elevation: 8,
      shadowColor: p.shadow,
      onSelected: onSelected,
      itemBuilder: (context) => items,
      child: child,
    );
  }
}

/// Helper to build a themed menu item.
PopupMenuItem<T> crypnoteMenuItem<T>({
  required T value,
  required String label,
  IconData? icon,
  bool danger = false,
}) {
  final color = danger ? AppColors.error : null;
  return PopupMenuItem<T>(
    value: value,
    child: Builder(
      builder: (context) {
        final p = CrypnotePalette.of(context);
        final resolved = color ?? p.textPrimary;
        return Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: resolved),
              const SizedBox(width: 10),
            ],
            Text(label,
                style: AppTypography.bodyMedium
                    .copyWith(color: resolved, fontSize: 13)),
          ],
        );
      },
    ),
  );
}
