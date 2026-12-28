import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:cotton/l10n/app_localization.dart';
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

    void showSoon() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              l10n?.reminderSoonBody ??
                  'A scheduled note will be ready to decrypt in 10 minutes.',
            ),
          ),
        );
      });
      onDue();
    }

    if (beforeReadyAt.isAfter(now)) {
      _beforeReadyTimer = Timer(beforeReadyAt.difference(now), () {
        showSoon();
      });
    }
    // The screen itself says when the note becomes ready.
    if (readyAt.isAfter(now)) {
      _readyTimer = Timer(readyAt.difference(now), onDue);
    }
  }
}
