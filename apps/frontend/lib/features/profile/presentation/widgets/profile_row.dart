import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A label with its value, as in the cards of the profile screen.
class ProfileRow extends StatelessWidget {
  const ProfileRow({
    super.key,
    required this.label,
    required this.value,
    this.valueFlex = 1,
  });

  final String label;
  final String value;

  /// Width of the value compared with that of the label.
  final int valueFlex;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium;
    final labelText = Text(
      label,
      style: style?.copyWith(color: p.textSecondary),
    );
    // In very large text the two would break mid-word side by side.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final valueText = Text(
      value,
      textAlign: stacked ? null : TextAlign.end,
      style: style?.copyWith(
        color: p.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
    if (stacked) {
      return SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [labelText, valueText],
        ),
      );
    }
    return Row(
      children: [
        Expanded(child: labelText),
        const SizedBox(width: 12),
        Expanded(flex: valueFlex, child: valueText),
      ],
    );
  }
}

/// Rows with a line between them.
class ProfileRows extends StatelessWidget {
  const ProfileRows({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final color = CottonPalette.of(context).borderSubtle;
    return CottonCard(
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(color: color, height: 25),
            child,
          ],
        ],
      ),
    );
  }
}
