import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/countdown.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class NearestWaitingCard extends ConsumerWidget {
  const NearestWaitingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentNearestEncryptBoxControllerProvider);
    final p = CottonPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final schedule = state.encryptBox?.scheduleAt;
    if (schedule == null) return const SizedBox.shrink();

    // The window opens before the expiry time that the note is scheduled for.
    final opensAt = schedule.subtract(NearestEncryptBoxModel.readyWindow);

    return CottonCard(
      padding: const EdgeInsets.all(16),
      showBorder: true,
      borderColor: p.borderSubtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CottonBadge(
                label: l10n.scheduledBadge,
                status: CottonBadgeStatus.pending,
                icon: Icons.schedule_rounded,
              ),
              const Spacer(),
              Text(
                l10n.noteIdLabel('${state.encryptBox?.codecrypt ?? ''}'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: p.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.nextUnlock,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.unlocksIn,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 6),
          Countdown(
            dateTime: opensAt,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: p.primaryOnSurface,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.calendar_today_rounded, size: 16, color: p.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.unlockWindowOpens(opensAt.formattedDateMonth, opensAt.formattedTime),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.fiveMinuteWarning,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}
