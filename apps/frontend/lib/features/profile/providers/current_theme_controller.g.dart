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
    extends $NotifierProvider<CurrentThemeController, CottonThemeMode> {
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
  Override overrideWithValue(CottonThemeMode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CottonThemeMode>(value),
    );
  }
}

String _$currentThemeControllerHash() =>
    r'a03ba3dd153842dd00dbb8fb301817955bc090c1';

abstract class _$CurrentThemeController extends $Notifier<CottonThemeMode> {
  CottonThemeMode build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<CottonThemeMode, CottonThemeMode>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CottonThemeMode, CottonThemeMode>,
              CottonThemeMode,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
