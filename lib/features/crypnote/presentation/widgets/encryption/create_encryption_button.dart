import 'package:crypnote/features/crypnote/providers/current_encryption_controller.dart';
import 'package:crypnote/features/authentication/providers/current_user_controller.dart';
import 'package:crypnote/features/crypnote/domain/entities/crypnote.dart';

import 'package:crypnote/features/crypnote/providers/schedule_options_provider.dart';
import 'package:crypnote/features/crypnote/providers/os_notification_service_provider.dart';
import 'package:crypnote/core/providers/text_editing_provider.dart';
import 'package:crypnote/core/static/elevated_button.dart';
import 'package:crypnote/core/static/spacing.dart';
import 'package:crypnote/core/static/text_themize.dart';
import 'package:crypnote/core/providers/selected_date.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

class CreateEncryptionButton extends ConsumerWidget {
  const CreateEncryptionButton({
    super.key,
    required this.onTap,
    required this.child,
  });

  final VoidCallback? onTap;

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: ElevatedButtonProperties.heightLarge,
      child: ElevatedButton(onPressed: onTap, child: child),
    );
  }
}

class EncryptionButton extends ConsumerWidget {
  const EncryptionButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(currentEncryptionControllerProvider.notifier);
    final selectedSchedule = ref.watch(
      selectedDateProvider(notifier.selectedSchedule),
    );
    final state = ref.watch(currentEncryptionControllerProvider);
    final user = ref.watch(currentUserControllerProvider);

    final note = ref.watch(textEditingControllerProvider(label: 'encryption'));

    void onEncryption() async {
      final currentUser = ref.read(currentUserControllerProvider).value;
      if (currentUser?.id == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Authenticated User Required !')),
        );
        return;
      }

      if (note.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Crypnote cannot be empty')),
        );
        return;
      }

      final now = DateTime.now();
      if (selectedSchedule != null && !selectedSchedule.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Schedule must be in the future')),
        );
        return;
      }

      if (selectedSchedule != null && selectedSchedule.isAfter(now) && selectedSchedule.isBefore(now.add(const Duration(minutes: 5)))) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Short decryption window'),
            content: const Text('This schedule is less than 5 minutes away. The note will be ready immediately and may expire soon. Continue?'),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Continue')),
            ],
          ),
        );
        if (proceed != true || !context.mounted) return;
      }

      final reminderEnabled = ref.read(scheduleReminderEnabledProvider);

      final crypnote = Crypnote(
        id: Uuid().v8obj(),
        userId: currentUser!.id!,
        body: note.text,
        createdAt: DateTime.now(),
        importanceLevel: state.importanceLevel ?? ImportanceLevel.levelFour,
      );

      await notifier.encryption(
        crypnote,
        selectedSchedule,
        reminderEnabled: reminderEnabled,
      );

      // OS local notification (Android) + in-app fallback already exists.
      if (selectedSchedule != null && reminderEnabled) {
        final os = ref.read(osNotificationServiceProvider);
        final granted = await os.ensurePermission();
        final created = ref.read(currentEncryptionControllerProvider).encryptBox;
        if (created != null) {
          await os.scheduleForEncryptBox(created);
        }
        if (!granted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('OS notification permission not granted; in-app reminders will be used while app is open.')),
          );
        }
      }

      note.clear();
    }

    return CreateEncryptionButton(
      onTap: state.isLoading == true ? null : onEncryption,
      child: state.isLoading == true
          ? CircularProgressIndicator()
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ElementSpacing.horizontal,
              children: [
                Icon(Icons.note_add, size: ElevatedButtonProperties.iconLarge),
                Text(
                  'Encryption',
                  style: context.titleLarge?.copyWith(
                    color: context.primary,
                    fontWeight: ElevatedButtonProperties.fontWeightLarge,
                  ),
                ),
              ],
            ),
    );
  }
}
