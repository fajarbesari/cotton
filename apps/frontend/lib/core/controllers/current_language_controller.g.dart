// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_language_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(CurrentLanguageController)
final currentLanguageControllerProvider = CurrentLanguageControllerProvider._();

final class CurrentLanguageControllerProvider
    extends $NotifierProvider<CurrentLanguageController, Lang?> {
  CurrentLanguageControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentLanguageControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentLanguageControllerHash();

  @$internal
  @override
  CurrentLanguageController create() => CurrentLanguageController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Lang? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Lang?>(value),
    );
  }
}

String _$currentLanguageControllerHash() =>
    r'e3b7f2ea0a0059309cc1791f2a77fc953b55f44b';

abstract class _$CurrentLanguageController extends $Notifier<Lang?> {
  Lang? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Lang?, Lang?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Lang?, Lang?>,
              Lang?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
