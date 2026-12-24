import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A simple web footer.
class CrypnoteFooter extends StatelessWidget {
  /// Creates a [CrypnoteFooter].
  const CrypnoteFooter({
    super.key,
    this.left,
    this.right,
  });

  final Widget? left;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.borderSubtle)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        children: [
          left ??
              Text('© 2026 Crypnote. Encrypted by default.',
                  style:
                      AppTypography.caption.copyWith(color: p.textSecondary)),
          if (right != null) right!,
        ],
      ),
    );
  }
}
