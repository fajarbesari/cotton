import 'package:crypnote/core/utils/extensions_date_time.dart';
import 'package:crypnote/features/crypnote/providers/current_encryption_controller.dart';
import 'package:crypnote/features/crypnote/providers/schedule_options_provider.dart';

import 'package:crypnote/core/static/text_themize.dart';
import 'package:crypnote/core/providers/selected_date.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class SchedulePicker extends HookConsumerWidget {
  const SchedulePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(currentEncryptionControllerProvider.notifier);

    final state = ref.watch(selectedDateProvider(notifier.selectedSchedule));

    final notifierPick = ref.watch(
      selectedDateProvider(notifier.selectedSchedule).notifier,
    );
    final reminderEnabled = ref.watch(scheduleReminderEnabledProvider);

    return Card.filled(
      color: context.tertiaryBackground,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                IconButton(
                  tooltip: 'Decryption schedule',
                  onPressed: () async {
                    if (state != null) {
                      notifierPick.set(null);
                      return;
                    }

                    final now = DateTime.now();
                    final date = await showDatePicker(
                      context: context,
                      initialDate: now,
                      firstDate: now,
                      lastDate: DateTime(now.year + 10),
                    );
                    if (date == null || !context.mounted) return;

                    final time = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(now),
                    );
                    if (time == null || !context.mounted) return;

                    notifierPick.set(
                      DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      ),
                    );
                  },
                  icon: state != null
                      ? Icon(Icons.check_box)
                      : Icon(Icons.check_box_outline_blank),
                ),
                Expanded(
                  child: state != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _scheduleTitle(context),
                            const SizedBox(height: 4),
                            Text(
                              "at ${state.formattedDateMonth} ${state.formattedTime}",
                              style: context.titleSmall?.copyWith(
                                color: context.onPrimaryBackground,
                              ),
                            ),
                          ],
                        )
                      : _scheduleTitle(context),
                ),
              ],
            ),
            if (state != null) ...[
              const SizedBox(height: 8),
              Text(
                'Decrypt window: last 5 minutes before expiry. Note is erased at schedule time.',
                style: context.label?.copyWith(color: context.grey),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reminder (at ready)'),
                subtitle: const Text('Reminds 10 minutes before ready and when ready (OS notification on supported Android devices; in-app fallback while app is open).'),
                value: reminderEnabled,
                onChanged: (v) => ref.read(scheduleReminderEnabledProvider.notifier).set(v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scheduleTitle(BuildContext context) => Text(
    'Decryption Schedule',
    style: context.titleSmall?.copyWith(color: context.onSurface),
    maxLines: 2,
  );
}
