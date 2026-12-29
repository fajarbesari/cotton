// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_profile_image.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Avatar of the signed-in user: either a bundled preset asset or a compressed
/// file picked by the user (see [AvatarStore]). Changes are sent to the user's
/// other devices, end-to-end encrypted.

@ProviderFor(CurrentProfileImage)
final currentProfileImageProvider = CurrentProfileImageProvider._();

/// Avatar of the signed-in user: either a bundled preset asset or a compressed
/// file picked by the user (see [AvatarStore]). Changes are sent to the user's
/// other devices, end-to-end encrypted.
final class CurrentProfileImageProvider
    extends $NotifierProvider<CurrentProfileImage, ImageProvider<Object>> {
  /// Avatar of the signed-in user: either a bundled preset asset or a compressed
  /// file picked by the user (see [AvatarStore]). Changes are sent to the user's
  /// other devices, end-to-end encrypted.
  CurrentProfileImageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentProfileImageProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentProfileImageHash();

  @$internal
  @override
  CurrentProfileImage create() => CurrentProfileImage();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImageProvider<Object> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImageProvider<Object>>(value),
    );
  }
}

String _$currentProfileImageHash() =>
    r'2ab497106f8077ec0b47f130bd0a4cbfcbc0026e';

/// Avatar of the signed-in user: either a bundled preset asset or a compressed
/// file picked by the user (see [AvatarStore]). Changes are sent to the user's
/// other devices, end-to-end encrypted.

abstract class _$CurrentProfileImage extends $Notifier<ImageProvider<Object>> {
  ImageProvider<Object> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ImageProvider<Object>, ImageProvider<Object>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ImageProvider<Object>, ImageProvider<Object>>,
              ImageProvider<Object>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
