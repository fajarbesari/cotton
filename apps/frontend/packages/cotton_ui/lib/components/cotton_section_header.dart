import 'package:material_ui/material_ui.dart';

import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A section header/divider for web layouts.
class CottonSectionHeader extends StatelessWidget {
  /// Creates a [CottonSectionHeader].
  const CottonSectionHeader({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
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
class CottonDivider extends StatelessWidget {
  /// Creates a [CottonDivider].
  const CottonDivider({super.key, this.height = 1});

  final double height;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Divider(color: p.borderSubtle, height: height, thickness: 1);
  }
}
