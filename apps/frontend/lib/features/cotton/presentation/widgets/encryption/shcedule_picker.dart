import 'dart:async';
import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/features/cotton/providers/current_encryption_controller.dart';
import 'package:cotton/features/cotton/providers/schedule_options_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:cotton/core/providers/selected_date.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class SchedulePicker extends HookConsumerWidget {
  const SchedulePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final notifier = ref.read(currentEncryptionControllerProvider.notifier);
    final state = ref.watch(selectedDateProvider(notifier.selectedSchedule));
    final notifierPick = ref.watch(selectedDateProvider(notifier.selectedSchedule).notifier);
    final reminderEnabled = ref.watch(scheduleReminderEnabledProvider);

    Future<void> pick() async {
      final now = DateTime.now();
      final date = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: now,
        lastDate: DateTime(now.year + 10),
      );
      if (date == null || !context.mounted) return;
      final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
      if (time == null || !context.mounted) return;
      notifierPick.set(DateTime(date.year, date.month, date.day, time.hour, time.minute));
    }

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n?.scheduleSection ?? 'Unlock schedule (optional)',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(l10n?.scheduleHelper ?? 'If scheduled, this note can only be unlocked during the set time window.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary)),
                  ],
                ),
              ),
              CottonToggle(
                value: state != null,
                onChanged: (v) async {
                  if (!v) {
                    notifierPick.set(null);
                  } else {
                    await pick();
                  }
                },
              ),
            ],
          ),
          if (state != null) ...[
            const SizedBox(height: 12),
            CottonInlineAlert(
              type: CottonInlineAlertType.warning,
              message: l10n?.unlockWindowInfo ?? 'Unlock window: last 5 minutes before the expiry time.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.schedule_rounded, size: 18, color: p.primaryOnSurface),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${state.formattedDateMonth} ${state.formattedTime}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600),
                  ),
                ),
                CottonButton(
                  label: l10n?.pickTime ?? 'Pick time',
                  variant: CottonButtonVariant.text,
                  height: 36,
                  onPressed: () { unawaited(pick()); },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n?.reminderToggle ?? 'Remind me',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(l10n?.reminderHelper ?? 'Local reminder on this device.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                CottonToggle(
                  value: reminderEnabled,
                  onChanged: (v) => ref.read(scheduleReminderEnabledProvider.notifier).set(v),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
