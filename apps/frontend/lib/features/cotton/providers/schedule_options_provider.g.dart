// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'schedule_options_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ScheduleReminderEnabled)
final scheduleReminderEnabledProvider = ScheduleReminderEnabledProvider._();

final class ScheduleReminderEnabledProvider
    extends $NotifierProvider<ScheduleReminderEnabled, bool> {
  ScheduleReminderEnabledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'scheduleReminderEnabledProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$scheduleReminderEnabledHash();

  @$internal
  @override
  ScheduleReminderEnabled create() => ScheduleReminderEnabled();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$scheduleReminderEnabledHash() =>
    r'b66ce186ba3cd3f2039fe9e506784cba9f970025';

abstract class _$ScheduleReminderEnabled extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
