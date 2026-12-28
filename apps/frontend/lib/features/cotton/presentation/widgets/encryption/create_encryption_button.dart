import 'dart:async';
import 'package:cotton/features/cotton/providers/current_encryption_controller.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/providers/schedule_options_provider.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/core/providers/selected_date.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

class EncryptionButton extends ConsumerWidget {
  const EncryptionButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(currentEncryptionControllerProvider.notifier);
    final selectedSchedule = ref.watch(selectedDateProvider(notifier.selectedSchedule));
    final state = ref.watch(currentEncryptionControllerProvider);
    final note = ref.watch(textEditingControllerProvider(label: 'encryption'));

    Future<void> onEncryption() async {
      final currentUser = ref.read(currentUserControllerProvider).value;
      if (currentUser?.id == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n?.sessionNotActive ?? 'Session not active. Please sign in again.')));
        return;
      }
      if (note.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n?.noteEmptyError ?? "Note can't be empty.")));
        return;
      }
      final now = DateTime.now();
      if (selectedSchedule != null && !selectedSchedule.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n?.scheduleFutureError ?? 'Choose a time in the future.')));
        return;
      }
      if (selectedSchedule != null && selectedSchedule.isAfter(now) && selectedSchedule.isBefore(now.add(const Duration(minutes: 5)))) {
        final proceed = await showCottonDialog<bool>(
          context: context,
          builder: (ctx) => CottonDialog(
            icon: Icons.schedule_rounded,
            title: l10n?.scheduleSoonTitle ?? 'Schedule is very soon',
            message: l10n?.scheduleSoonBody ?? 'This schedule is less than 5 minutes away. Continue?',
            secondaryLabel: l10n?.cancel ?? 'Cancel',
            primaryLabel: l10n?.continueAction ?? 'Continue',
            onSecondary: () => Navigator.of(ctx).pop(false),
            onPrimary: () => Navigator.of(ctx).pop(true),
          ),
        );
        if (proceed != true || !context.mounted) return;
      }

      final reminderEnabled = ref.read(scheduleReminderEnabledProvider);
      final newCotton = Cotton(
        id: Uuid().v8obj(),
        userId: currentUser!.id!,
        body: note.text,
        createdAt: DateTime.now(),
        importanceLevel: state.importanceLevel ?? ImportanceLevel.levelFour,
      );
      final created = await notifier.encryption(newCotton, selectedSchedule, reminderEnabled: reminderEnabled);
      // After a failure the text and schedule stay, so nothing has to be
      // written again.
      if (created == null || !context.mounted) return;
      note.clear();
      unawaited(ref.read(selectedDateProvider(notifier.selectedSchedule).notifier).set(null));

      if (selectedSchedule != null && reminderEnabled) {
        final os = ref.read(osNotificationServiceProvider);
        final granted = await os.ensurePermission();
        if (!context.mounted) return;
        if (!granted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n?.reminderHelper ?? 'Local reminder on this device.')),
          );
        } else if (await os.shouldAskForExactReminders() && context.mounted) {
          final open = await showCottonDialog<bool>(
            context: context,
            builder: (ctx) => CottonDialog(
              icon: Icons.alarm_rounded,
              title: l10n?.exactReminderTitle ?? 'Get reminders on time?',
              message: l10n?.exactReminderBody ??
                  'Android may deliver reminders late, after the 5-minute unlock window has closed. Allow alarms and reminders for Cotton to get them on time.',
              secondaryLabel: l10n?.notNow ?? 'Not now',
              primaryLabel: l10n?.openSettings ?? 'Open settings',
              onSecondary: () => Navigator.of(ctx).pop(false),
              onPrimary: () => Navigator.of(ctx).pop(true),
            ),
          );
          if (open == true) await os.openExactReminderSettings();
        }
      }
    }

    return CottonButton(
      label: l10n?.encryptAndSave ?? 'Encrypt & save',
      icon: Icons.lock_outline_rounded,
      expand: true,
      isLoading: state.isLoading == true,
      onPressed: state.isLoading == true ? null : () { unawaited(onEncryption()); },
    );
  }
}
