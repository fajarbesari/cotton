import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A themed linear progress indicator.
class CottonProgressBar extends StatelessWidget {
  /// Creates a [CottonProgressBar].
  const CottonProgressBar({super.key, required this.value, this.label});

  /// Progress value from 0.0 to 1.0.
  final double value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final clamped = value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Row(
            children: [
              Expanded(
                  child: Text(label!,
                      style: AppTypography.caption
                          .copyWith(color: p.textSecondary))),
              Text('${(clamped * 100).round()}%',
                  style: AppTypography.caption.copyWith(
                      color: AppColors.primary, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 8,
            backgroundColor: p.border,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      ],
    );
  }
}
