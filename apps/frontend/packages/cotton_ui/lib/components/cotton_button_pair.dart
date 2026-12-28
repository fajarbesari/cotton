import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'cotton_button.dart';

/// Two actions side by side, or stacked with [primary] on top when either
/// label would not fit in half the width.
class CottonButtonPair extends StatelessWidget {
  /// Creates a [CottonButtonPair].
  const CottonButtonPair({
    super.key,
    required this.secondary,
    required this.primary,
    this.gap = 12,
  });

  /// The action shown first when side by side.
  final CottonButton secondary;

  /// The action shown last when side by side, and on top when stacked.
  final CottonButton primary;

  /// Space between the two buttons.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final widest = math.max(
      secondary.naturalWidth(context),
      primary.naturalWidth(context),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (widest * 2 + gap <= constraints.maxWidth) {
          return Row(
            children: [
              Expanded(child: secondary),
              SizedBox(width: gap),
              Expanded(child: primary),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            primary,
            SizedBox(height: gap),
            secondary,
          ],
        );
      },
    );
  }
}
