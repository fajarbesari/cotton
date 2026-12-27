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
      if (created != null && selectedSchedule != null && reminderEnabled) {
        final os = ref.read(osNotificationServiceProvider);
        final granted = await os.ensurePermission();
        if (!granted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n?.reminderHelper ?? 'Local reminder on this device.')),
          );
        }
      }
      note.clear();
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
