// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_profile_image.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Current profile avatar.
///
/// The avatar is stored 100% locally: either a bundled preset asset or a
/// compressed file picked by the user (see [AvatarStore]). Nothing here is
/// uploaded or included in any sync payload.

@ProviderFor(CurrentProfileImage)
final currentProfileImageProvider = CurrentProfileImageProvider._();

/// Current profile avatar.
///
/// The avatar is stored 100% locally: either a bundled preset asset or a
/// compressed file picked by the user (see [AvatarStore]). Nothing here is
/// uploaded or included in any sync payload.
final class CurrentProfileImageProvider
    extends $NotifierProvider<CurrentProfileImage, ImageProvider<Object>> {
  /// Current profile avatar.
  ///
  /// The avatar is stored 100% locally: either a bundled preset asset or a
  /// compressed file picked by the user (see [AvatarStore]). Nothing here is
  /// uploaded or included in any sync payload.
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
    r'cf33a38430bf078f792cc1ba8b022c2f35a33a17';

/// Current profile avatar.
///
/// The avatar is stored 100% locally: either a bundled preset asset or a
/// compressed file picked by the user (see [AvatarStore]). Nothing here is
/// uploaded or included in any sync payload.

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
