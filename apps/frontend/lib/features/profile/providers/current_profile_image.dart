import 'dart:async';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/utils/logging.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_profile_image.g.dart';

/// Current profile avatar.
///
/// The avatar is stored 100% locally: either a bundled preset asset or a
/// compressed file picked by the user (see [AvatarStore]). Nothing here is
/// uploaded or included in any sync payload.
@riverpod
class CurrentProfileImage extends _$CurrentProfileImage {
  final _user = locator<UserModel>();
  final _store = AvatarStore();

  /// Raw persisted value of the avatar currently shown; drives [isCustom].
  String _value = AvatarStore.defaultAsset;

  @override
  ImageProvider build() {
    _value = AvatarStore.defaultAsset;
    unawaited(_restore());
    return AssetImage(AvatarStore.defaultAsset);
  }

  /// The 9 bundled preset avatars (unchanged from before).
  List<ImageProvider> get presets => _user.getProfileImages();

  /// `true` when the avatar comes from a user-picked file instead of a preset.
  bool get isCustom => AvatarStore.isFileValue(_value);

  // --- Legacy API kept so older call sites keep compiling ---------------

  List<AssetImage> get assets => _user.getProfileImages();

  Future<void> initialize() => _restore();

  Future<void> changeProfile(AssetImage updatedImage) =>
      setFromPreset(updatedImage.assetName);

  // --- Contract API ------------------------------------------------------

  /// Switches to a bundled preset, e.g. `assets/avatars/avatar_3.png`.
  /// Any previously stored custom file is cleaned up.
  Future<void> setFromPreset(String assetName) async {
    if (!AvatarStore.isAssetValue(assetName)) {
      throw cottonException('Unknown preset avatar "$assetName"');
    }
    await _store.writeValue(assetName);
    _apply(assetName, AssetImage(assetName));
  }

  /// Persists the image behind [sourcePath] (a path returned by [AvatarPicker])
  /// as the new local avatar: read → compress/resize → store → cleanup old.
  /// Throws [cottonException] when the source is missing, unreadable or is not
  /// a decodable image.
  Future<void> setFromPickedFile(String sourcePath) async {
    final value = await _store.saveFromSource(sourcePath);
    final resolved = await _store.resolve(value);
    if (resolved == null) {
      throw cottonException('Could not load the avatar that was just saved');
    }
    _apply(value, resolved);
  }

  /// Restores the default preset avatar and removes any stored custom file.
  Future<void> resetToDefault() async {
    await _store.writeValue(AvatarStore.defaultAsset);
    _apply(AvatarStore.defaultAsset, const AssetImage(AvatarStore.defaultAsset));
  }

  Future<void> _restore() async {
    try {
      final value = await _store.readValue();
      if (value == null) return;
      final resolved = await _store.resolve(value);
      if (resolved == null) {
        Logging.messages(
          'stored avatar could not be resolved, using default',
          LoggingInfo.WARNING,
        );
        return;
      }
      _apply(value, resolved);
    } catch (e) {
      Logging.messages('avatar restore failed: $e', LoggingInfo.FAIL);
    }
  }

  /// Keeps `_value` and `state` in sync; ignores a notifier disposed while an
  /// async operation was in flight.
  void _apply(String value, ImageProvider provider) {
    _value = value;
    try {
      state = provider;
    } catch (_) {
      // Notifier no longer mounted — persistence already succeeded.
    }
  }
}
