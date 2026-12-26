import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../features/cotton/domain/entities/encryptbox.dart';

class ScheduleReminderService {
  Timer? _readyTimer;
  Timer? _beforeReadyTimer;
  int? _scheduledForId;

  void cancel() {
    _readyTimer?.cancel();
    _beforeReadyTimer?.cancel();
    _readyTimer = null;
    _beforeReadyTimer = null;
    _scheduledForId = null;
  }

  void scheduleFor(
    EncryptBox? box,
    BuildContext context, {
    required void Function() onDue,
  }) {
    if (box?.id == null || box?.scheduleAt == null || box?.reminderEnabled != true) {
      if (_scheduledForId != null) cancel();
      return;
    }
    if (_scheduledForId == box!.id) return;
    cancel();
    _scheduledForId = box.id;

    final now = DateTime.now();
    final scheduleAt = box.scheduleAt!;
    final readyAt = scheduleAt.subtract(const Duration(minutes: 5));
    final beforeReadyAt = readyAt.subtract(const Duration(minutes: 10));

    void show(String message) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.showSnackBar(SnackBar(content: Text(message)));
      });
      onDue();
    }

    if (beforeReadyAt.isAfter(now)) {
      _beforeReadyTimer = Timer(beforeReadyAt.difference(now), () {
        show('Reminder: scheduled note will be ready in 10 minutes.');
      });
    }
    if (readyAt.isAfter(now)) {
      _readyTimer = Timer(readyAt.difference(now), () {
        show('Reminder: scheduled note is ready to decrypt (5 minutes left).');
      });
    } else if (now.isBefore(scheduleAt)) {
      // already ready
      show('Reminder: scheduled note is ready to decrypt now.');
    }
  }
}
