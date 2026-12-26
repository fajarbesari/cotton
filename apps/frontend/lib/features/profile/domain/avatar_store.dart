import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/profile/domain/avatar_compressor.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/services/preferences.dart';
import 'package:flutter/painting.dart';
import 'package:uuid/uuid.dart';

import 'avatar_store_platform.dart';
import 'avatar_store_platform_stub.dart'
    if (dart.library.io) 'avatar_store_platform_io.dart'
    if (dart.library.js_interop) 'avatar_store_platform_web.dart';

/// Local-only storage + resolution for the profile avatar.
///
/// The persisted value (Hive key `PROFILE_IMAGE_KEY` via [Preferences]) is
/// backward compatible:
/// - legacy `assets/avatars/avatar_N.png` → [AssetImage];
/// - new `avatars/<file>` → local file (FileImage) or browser blob
///   (MemoryImage on web).
///
/// Only the *value* is a short relative string — it never contains image
/// bytes, notes, PINs or secret keys, and it is never part of any sync
/// payload (sync reads the ciphertext database, not this Hive box).
class AvatarStore {
  AvatarStore({Preferences? preferences, AvatarStorePlatform? platform})
      : _preferencesOverride = preferences,
        _platformOverride = platform;

  /// Hive key holding the current avatar value. Same key as before the
  /// custom-avatar feature so existing installs keep their avatar.
  static const String profileImageKey = 'PROFILE_IMAGE_KEY';

  /// Value representing the built-in default avatar (also the reset target).
  static const String defaultAsset = 'assets/avatars/avatar_1.png';

  static const String _filePrefix = 'avatars/';

  Preferences? _preferencesOverride;
  AvatarStorePlatform? _platformOverride;

  Preferences get _preferences => _preferencesOverride ??= locator<Preferences>();
  AvatarStorePlatform get _platform => _platformOverride ??= AvatarStorePlatformImpl();

  /// `assets/...` values are bundled preset avatars.
  static bool isAssetValue(String value) => value.startsWith('assets/');

  /// `avatars/...` values are user-picked files stored locally.
  static bool isFileValue(String value) => value.startsWith(_filePrefix);

  /// Returns the bare file name of a file value, or `null` for other shapes.
  static String? fileNameOf(String value) =>
      isFileValue(value) ? value.substring(_filePrefix.length) : null;

  /// Reads the raw persisted value (`null` when never set).
  Future<String?> readValue() => _preferences.get(profileImageKey);

  /// Persists [value] and removes any stored avatar file that is no longer
  /// referenced, so replaced/abandoned files never pile up.
  Future<void> writeValue(String value) async {
    if (!isAssetValue(value) && !isFileValue(value)) {
      throw cottonException('Refusing to store an unknown avatar value "$value"');
    }
    final stored = await _preferences.send(profileImageKey, value);
    if (!stored) {
      throw cottonException('Could not save the avatar preference');
    }
    await _platform.deleteAllExcept(fileNameOf(value));
  }

  /// Resolves a persisted value to the [ImageProvider] to display.
  /// Returns `null` for unknown shapes or a missing local file.
  Future<ImageProvider?> resolve(String value) async {
    if (isAssetValue(value)) return AssetImage(value);
    final fileName = fileNameOf(value);
    if (fileName == null || fileName.isEmpty) return null;
    try {
      return await _platform.resolveFile(fileName);
    } catch (_) {
      return null;
    }
  }

  /// Resolves whatever is currently persisted (or `null` if unset/invalid).
  Future<ImageProvider?> resolveCurrent() async {
    final value = await readValue();
    if (value == null) return null;
    return resolve(value);
  }

  /// Reads [sourcePath] (a real file path, or a registry id on web), compresses
  /// it, stores it locally, persists the new value and cleans up the previous
  /// file. Returns the persisted value.
  ///
  /// Throws [cottonException] when the source is missing/unreadable or is not
  /// a decodable image.
  Future<String> saveFromSource(String sourcePath) async {
    final bytes = await _readSource(sourcePath);
    return saveFromBytes(bytes);
  }

  /// Compresses [raw] and persists it as the current avatar.
  Future<String> saveFromBytes(Uint8List raw) async {
    final CompressedAvatar compressed;
    try {
      compressed = AvatarCompressor.compress(raw);
    } on cottonException {
      rethrow;
    } catch (e) {
      throw cottonException('Could not process the selected image', e);
    }

    final fileName = '${const Uuid().v4()}.${compressed.extension}';
    final value = '$_filePrefix$fileName';

    await _platform.write(fileName, compressed.bytes);
    await writeValue(value);
    return value;
  }

  Future<Uint8List> _readSource(String sourcePath) async {
    if (sourcePath.isEmpty) {
      throw cottonException('The selected avatar source is empty');
    }
    // Picked bytes held in memory (web or path-less providers).
    final pending = AvatarPickRegistry.take(sourcePath);
    if (pending != null) {
      if (pending.isEmpty) {
        throw cottonException('The selected avatar image is empty');
      }
      return pending;
    }
    return _platform.readFile(sourcePath);
  }
}
