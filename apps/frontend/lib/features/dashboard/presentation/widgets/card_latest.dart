import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LatestCard extends ConsumerWidget {
  const LatestCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardControllerProvider);
    final p = CottonPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final last = state.last;
    final hasActivity = last?.latestDecryptionAt != null;

    return CottonCard(
      padding: const EdgeInsets.all(16),
      showBorder: true,
      borderColor: p.borderSubtle,
      child: hasActivity
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.lastUnlocked,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    CottonBadge(
                      label: l10n.unlockedBadge,
                      status: CottonBadgeStatus.success,
                      icon: Icons.lock_open_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.description_outlined, color: AppColors.success),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            last!.latestDecryptionAt?.formattedDateMonth ?? '',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            last.latestDecryptionAt?.formattedTime ?? '',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: p.textSecondary,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.noteIdLabel('${last.codecrypt}'),
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: p.textSecondary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Icon(Icons.history_rounded, color: p.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.noActivityYet,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.noActivityYetDesc,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: p.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
