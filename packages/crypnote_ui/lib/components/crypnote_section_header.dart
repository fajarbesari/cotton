import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A section header/divider for web layouts.
class CrypnoteSectionHeader extends StatelessWidget {
  /// Creates a [CrypnoteSectionHeader].
  const CrypnoteSectionHeader({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Row(
      children: [
        Expanded(
            child: Text(title,
                style: AppTypography.titleMedium
                    .copyWith(color: p.textPrimary, fontSize: 16))),
        if (action != null) action!,
      ],
    );
  }
}

/// A themed divider.
class CrypnoteDivider extends StatelessWidget {
  /// Creates a [CrypnoteDivider].
  const CrypnoteDivider({super.key, this.height = 1});

  final double height;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Divider(color: p.borderSubtle, height: height, thickness: 1);
  }
}
