import 'package:material_ui/material_ui.dart';

import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A simple web footer.
class CottonFooter extends StatelessWidget {
  /// Creates a [CottonFooter].
  const CottonFooter({
    super.key,
    this.left,
    this.right,
  });

  final Widget? left;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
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
              Text('© 2026 Cotton. Encrypted by default.',
                  style:
                      AppTypography.caption.copyWith(color: p.textSecondary)),
          if (right != null) right!,
        ],
      ),
    );
  }
}
