import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';
import 'cotton_button.dart';

/// An empty state placeholder for lists, search results, or empty vaults.
class CottonEmptyState extends StatelessWidget {
  /// Creates a [CottonEmptyState].
  const CottonEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_rounded,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                  border: Border.all(color: p.borderSubtle),
                ),
                child: Icon(icon, color: AppColors.primary, size: 32),
              ),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style:
                      AppTypography.titleMedium.copyWith(color: p.textPrimary)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium
                      .copyWith(color: p.textSecondary)),
              if (actionLabel != null) ...[
                const SizedBox(height: 18),
                CottonButton(
                    label: actionLabel!,
                    onPressed: onAction,
                    icon: Icons.add_rounded),
              ],
              if (secondaryActionLabel != null) ...[
                const SizedBox(height: 8),
                CottonButton(
                    label: secondaryActionLabel!,
                    variant: CottonButtonVariant.text,
                    onPressed: onSecondaryAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
