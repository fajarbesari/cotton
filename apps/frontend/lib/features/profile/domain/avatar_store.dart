import 'dart:convert';
import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/profile/domain/avatar_compressor.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/services/preferences.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';

import 'avatar_store_platform.dart';
import 'avatar_store_platform_stub.dart'
    if (dart.library.io) 'avatar_store_platform_io.dart'
    if (dart.library.js_interop) 'avatar_store_platform_web.dart';

/// Storage + resolution for the profile avatar on this device. `AvatarSetting`
/// sends it to the user's other devices, end-to-end encrypted.
///
/// Each user of the device has their own value (Hive key `PROFILE_IMAGE_KEY`
/// plus the user, via [Preferences]). Its shape is backward compatible:
/// - legacy `assets/avatars/avatar_N.png` → [AssetImage];
/// - new `avatars/<file>` → local file (FileImage) or browser blob
///   (MemoryImage on web).
///
/// Only the *value* is a short relative string — it never contains image
/// bytes, notes, PINs or secret keys.
class AvatarStore {
  AvatarStore({this.userId, Preferences? preferences, AvatarStorePlatform? platform})
      : _preferencesOverride = preferences,
        _platformOverride = platform;

  /// The local user the avatar belongs to; null while nobody is signed in.
  final int? userId;

  /// Hive key of the one avatar that earlier releases kept for all users of a
  /// device. The first user to need an avatar takes it over.
  static const String profileImageKey = 'PROFILE_IMAGE_KEY';

  /// Value representing the built-in default avatar (also the reset target).
  static const String defaultAsset = 'assets/avatars/avatar_1.png';

  static const String _filePrefix = 'avatars/';

  String get _key => userId == null ? profileImageKey : '$profileImageKey.$userId';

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
  Future<String?> readValue() async {
    final value = await _preferences.get(_key);
    if (value != null || userId == null) return value;
    final legacy = await _preferences.get(profileImageKey);
    if (legacy == null || !await _preferences.send(_key, legacy)) return legacy;
    await _preferences.delete(profileImageKey);
    return legacy;
  }

  /// Persists [value] and removes the file of the avatar it replaces, so
  /// replaced files never pile up.
  Future<void> writeValue(String value) async {
    if (!isAssetValue(value) && !isFileValue(value)) {
      throw CottonException('Refusing to store an unknown avatar value "$value"');
    }
    final previous = await readValue();
    final stored = await _preferences.send(_key, value);
    if (!stored) {
      throw CottonException('Could not save the avatar preference');
    }
    final replaced = previous == null ? null : fileNameOf(previous);
    if (replaced != null && previous != value) await _platform.delete(replaced);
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
  /// Throws [CottonException] when the source is missing/unreadable or is not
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
    } on CottonException {
      rethrow;
    } catch (e) {
      throw CottonException('Could not process the selected image', e);
    }

    return _saveFile(compressed.bytes, compressed.extension);
  }

  Future<String> _saveFile(Uint8List bytes, String extension) async {
    final fileName = '${const Uuid().v4()}.$extension';
    final value = '$_filePrefix$fileName';

    await _platform.write(fileName, bytes);
    await writeValue(value);
    return value;
  }

  /// The current avatar for another device: its kind on the first line, then the
  /// name of the preset or the bytes of the picture. Null when there is none.
  Future<List<int>?> export() async {
    final value = await readValue();
    if (value == null) return null;
    if (isAssetValue(value)) return utf8.encode('asset\n$value');
    final fileName = fileNameOf(value);
    if (fileName == null) return null;
    var bytes = await _platform.read(fileName);
    if (bytes == null) return null;
    var extension = fileName.split('.').last;
    if (bytes.length > AvatarCompressor.targetBytes) {
      // Stored by a release that allowed larger files.
      final smaller = AvatarCompressor.compress(bytes);
      bytes = smaller.bytes;
      extension = smaller.extension;
    }
    return [...utf8.encode('$extension\n'), ...bytes];
  }

  /// Takes over what [export] returned on another device. Throws a
  /// [FormatException] when that is not an avatar.
  Future<void> import(Uint8List exported) async {
    final end = exported.indexOf(0x0a);
    if (end < 0) throw const FormatException('avatar without a kind');
    final content = Uint8List.sublistView(exported, end + 1);
    final kind = latin1.decode(Uint8List.sublistView(exported, 0, end));
    switch (kind) {
      case 'asset':
        final asset = utf8.decode(content);
        if (!_preset.hasMatch(asset)) {
          throw const FormatException('unknown preset avatar');
        }
        await writeValue(asset);
      case 'jpg' || 'png':
        // Only the header is read, so a huge picture is refused cheaply.
        final info = img.findDecoderForData(content)?.startDecode(content);
        if (info == null ||
            info.width > AvatarCompressor.maxSide ||
            info.height > AvatarCompressor.maxSide) {
          throw const FormatException('not an avatar picture');
        }
        await _saveFile(content, kind);
      default:
        throw const FormatException('unknown kind of avatar');
    }
  }

  static final _preset = RegExp(r'^assets/avatars/avatar_[1-9]\.png$');

  Future<Uint8List> _readSource(String sourcePath) async {
    if (sourcePath.isEmpty) {
      throw CottonException('The selected avatar source is empty');
    }
    // Picked bytes held in memory (web or path-less providers).
    final pending = AvatarPickRegistry.take(sourcePath);
    if (pending != null) {
      if (pending.isEmpty) {
        throw CottonException('The selected avatar image is empty');
      }
      return pending;
    }
    return _platform.readFile(sourcePath);
  }
}
