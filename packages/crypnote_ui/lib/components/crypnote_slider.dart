import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/crypnote_palette.dart';

/// A themed slider for settings like auto-lock timer.
class CrypnoteSlider extends StatelessWidget {
  /// Creates a [CrypnoteSlider].
  const CrypnoteSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.label,
    this.valueLabel,
    this.enabled = true,
  });

  /// Current value.
  final double value;

  /// Called when the value changes.
  final ValueChanged<double>? onChanged;

  /// Minimum value.
  final double min;

  /// Maximum value.
  final double max;

  /// Discrete divisions.
  final int? divisions;

  /// Optional label above the slider.
  final String? label;

  /// Optional formatted value label.
  final String? valueLabel;

  /// Whether enabled.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null || valueLabel != null)
            Row(
              children: [
                if (label != null)
                  Expanded(
                    child: Text(
                      label!,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                if (valueLabel != null)
                  Text(
                    valueLabel!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
              ],
            ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: p.border,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.12),
              valueIndicatorColor: AppColors.primary,
              valueIndicatorTextStyle: const TextStyle(
                color: Color(0xFF031427),
                fontWeight: FontWeight.w700,
              ),
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              label: valueLabel,
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ],
      ),
    );
  }
}
