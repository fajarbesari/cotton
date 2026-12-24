import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/schedule_reminder_service.dart';

final scheduleReminderServiceProvider = Provider<ScheduleReminderService>((ref) {
  final service = ScheduleReminderService();
  ref.onDispose(service.cancel);
  return service;
});
