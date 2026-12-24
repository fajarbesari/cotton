import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'schedule_options_provider.g.dart';

@riverpod
class ScheduleReminderEnabled extends _$ScheduleReminderEnabled {
  @override
  bool build() => true;

  void set(bool value) => state = value;
}
