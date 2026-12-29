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
      _wait(beforeReadyAt.difference(now), showSoon, (t) => _beforeReadyTimer = t);
    }
    // The screen itself says when the note becomes ready.
    if (readyAt.isAfter(now)) {
      _wait(readyAt.difference(now), onDue, (t) => _readyTimer = t);
    }
  }

  static const _longestTimer = Duration(days: 1);

  /// Runs [then] after [time]. Browsers fire a timer of more than 24.8 days
  /// right away, so a long wait takes several. [keep] gets the current one.
  void _wait(Duration time, void Function() then, void Function(Timer) keep) =>
      keep(
        time <= _longestTimer
            ? Timer(time, then)
            : Timer(_longestTimer, () => _wait(time - _longestTimer, then, keep)),
      );
}
