// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_theme_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(CurrentThemeController)
final currentThemeControllerProvider = CurrentThemeControllerProvider._();

final class CurrentThemeControllerProvider
    extends $NotifierProvider<CurrentThemeController, cottonThemeMode> {
  CurrentThemeControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentThemeControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentThemeControllerHash();

  @$internal
  @override
  CurrentThemeController create() => CurrentThemeController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(cottonThemeMode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<cottonThemeMode>(value),
    );
  }
}

String _$currentThemeControllerHash() =>
    r'2491d4803404c7df72da0dad0b1f3b2ede6380f0';

abstract class _$CurrentThemeController extends $Notifier<cottonThemeMode> {
  cottonThemeMode build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<cottonThemeMode, cottonThemeMode>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<cottonThemeMode, cottonThemeMode>,
              cottonThemeMode,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
