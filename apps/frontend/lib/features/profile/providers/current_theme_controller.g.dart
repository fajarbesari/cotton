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
    r'b2d2ec50ac6c140c3727e0f22de0834f6a53e9de';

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
