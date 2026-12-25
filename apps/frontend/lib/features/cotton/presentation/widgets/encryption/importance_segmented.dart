import 'package:cotton/features/cotton/providers/current_encryption_controller.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ImportanceLevelSegementedButton extends ConsumerWidget {
  const ImportanceLevelSegementedButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final notifier = ref.watch(currentEncryptionControllerProvider.notifier);
    final state = ref.watch(currentEncryptionControllerProvider);
    final selected = state.importanceLevel ?? ImportanceLevel.levelFour;

    String labelFor(ImportanceLevel e) => switch (e) {
      ImportanceLevel.levelOne => l10n?.priorityLow ?? 'Low',
      ImportanceLevel.levelTwo => l10n?.priorityNormal ?? 'Normal',
      ImportanceLevel.levelThree => l10n?.priorityHigh ?? 'High',
      ImportanceLevel.levelFour => l10n?.priorityCritical ?? 'Critical',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonSectionHeader(title: l10n?.prioritySection ?? 'Priority'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ImportanceLevel.values.map((e) {
            final isSelected = e == selected;
            return ChoiceChip(
              label: Text(labelFor(e)),
              selected: isSelected,
              onSelected: (_) => notifier.importanceLevel = e,
              selectedColor: AppColors.primary.withValues(alpha: 0.16),
              labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: isSelected ? p.primaryOnSurface : p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
              side: BorderSide(color: isSelected ? p.primaryOnSurface : p.borderSubtle),
              backgroundColor: p.surfaceDim,
              showCheckmark: false,
            );
          }).toList(),
        ),
      ],
    );
  }
}
