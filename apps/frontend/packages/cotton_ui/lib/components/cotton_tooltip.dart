import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/cotton_palette.dart';

/// A themed tooltip for web hover/desktop usage.
class CottonTooltip extends StatelessWidget {
  /// Creates a [CottonTooltip].
  const CottonTooltip({
    super.key,
    required this.message,
    required this.child,
  });

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceBright : p.textPrimary,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.borderSubtle),
      ),
      textStyle: TextStyle(
        color: isDark ? Colors.white : Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      child: child,
    );
  }
}
