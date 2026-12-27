import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A themed radio row.
class CottonRadio<T> extends StatelessWidget {
  /// Creates a [CottonRadio].
  const CottonRadio({
    super.key,
    required this.value,
    required this.groupValue,
    required this.onChanged,
    required this.label,
    this.description,
  });

  final T value;
  final T? groupValue;
  final ValueChanged<T?>? onChanged;
  final String label;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final handler = onChanged;
    final radio = Radio<T>(
      value: value,
      activeColor: AppColors.primary,
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.primary;
        }
        return p.border;
      }),
    );
    return InkWell(
      onTap: handler == null ? null : () => handler(value),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: handler == null
                  ? radio
                  : RadioGroup<T>(
                      groupValue: groupValue,
                      onChanged: handler,
                      child: radio,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: AppTypography.bodyMedium.copyWith(
                          color: p.textPrimary, fontWeight: FontWeight.w500)),
                  if (description != null)
                    Text(description!,
                        style: AppTypography.caption
                            .copyWith(color: p.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
