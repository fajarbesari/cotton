// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'nearest_encryptbox_notifier.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(NearestEncryptBoxNotifier)
final nearestEncryptBoxProvider = NearestEncryptBoxNotifierProvider._();

final class NearestEncryptBoxNotifierProvider
    extends $StreamNotifierProvider<NearestEncryptBoxNotifier, NearestFlow> {
  NearestEncryptBoxNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'nearestEncryptBoxProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$nearestEncryptBoxNotifierHash();

  @$internal
  @override
  NearestEncryptBoxNotifier create() => NearestEncryptBoxNotifier();
}

String _$nearestEncryptBoxNotifierHash() =>
    r'a9980958cdf82d5b7c09afeb06989e104fa8f727';

abstract class _$NearestEncryptBoxNotifier
    extends $StreamNotifier<NearestFlow> {
  Stream<NearestFlow> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<NearestFlow>, NearestFlow>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<NearestFlow>, NearestFlow>,
              AsyncValue<NearestFlow>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
