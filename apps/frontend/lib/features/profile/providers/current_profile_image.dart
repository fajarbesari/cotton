import 'dart:async';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/utils/logging.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:cotton/features/profile/domain/synced_settings.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_profile_image.g.dart';

/// Avatar of the signed-in user: either a bundled preset asset or a compressed
/// file picked by the user (see [AvatarStore]). Changes are sent to the user's
/// other devices, end-to-end encrypted.
@riverpod
class CurrentProfileImage extends _$CurrentProfileImage {
  final _user = locator<UserModel>();
  AvatarStore _store = AvatarStore();

  /// Raw persisted value of the avatar currently shown; drives [isCustom].
  String _value = AvatarStore.defaultAsset;

  /// The avatar of [_store], once it was loaded.
  ImageProvider? _shown;

  @override
  ImageProvider build() {
    final userId = ref.watch(
      authStateControllerProvider.select((auth) => auth.user?.id),
    );
    // A pull brings in a new avatar. Keep the old one until that is loaded.
    if (_store.userId != userId) {
      _value = AvatarStore.defaultAsset;
      _shown = null;
    }
    _store = AvatarStore(userId: userId);
    unawaited(_restore());
    return _shown ?? const AssetImage(AvatarStore.defaultAsset);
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
      throw CottonException('Unknown preset avatar "$assetName"');
    }
    await _store.writeValue(assetName);
    _apply(assetName, AssetImage(assetName));
    await _changed();
  }

  /// Persists the image behind [sourcePath] (a path returned by [AvatarPicker])
  /// as the new local avatar: read → compress/resize → store → cleanup old.
  /// Throws [CottonException] when the source is missing, unreadable or is not
  /// a decodable image.
  Future<void> setFromPickedFile(String sourcePath) async {
    final value = await _store.saveFromSource(sourcePath);
    final resolved = await _store.resolve(value);
    if (resolved == null) {
      throw CottonException('Could not load the avatar that was just saved');
    }
    _apply(value, resolved);
    await _changed();
  }

  /// Restores the default preset avatar and removes any stored custom file.
  Future<void> resetToDefault() async {
    await _store.writeValue(AvatarStore.defaultAsset);
    _apply(AvatarStore.defaultAsset, const AssetImage(AvatarStore.defaultAsset));
    await _changed();
  }

  /// Sends the new avatar to the user's other devices.
  Future<void> _changed() async {
    final userId = _store.userId;
    if (userId == null || !ref.mounted) return;
    await ref
        .read(cottonSyncServiceProvider)
        .settingChanged(userId, AvatarSetting.id);
  }

  Future<void> _restore() async {
    final store = _store;
    try {
      final value = await store.readValue();
      if (value == null) return;
      final resolved = await store.resolve(value);
      // Someone else signed in meanwhile.
      if (!identical(store, _store)) return;
      if (resolved == null) {
        Logging.messages(
          'stored avatar could not be resolved, using default',
          LoggingInfo.warning,
        );
        return;
      }
      _apply(value, resolved);
    } catch (e) {
      Logging.messages('avatar restore failed: $e', LoggingInfo.fail);
    }
  }

  /// Keeps `_value` and `state` in sync; ignores a notifier disposed while an
  /// async operation was in flight.
  void _apply(String value, ImageProvider provider) {
    _value = value;
    _shown = provider;
    try {
      state = provider;
    } catch (_) {
      // Notifier no longer mounted — persistence already succeeded.
    }
  }
}
