import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:flutter/painting.dart';
import 'package:hive/hive.dart';

import 'avatar_store_platform.dart';

/// Web avatar storage. The browser has no file system, so custom avatar bytes
/// live in a dedicated local Hive box (IndexedDB) — never uploaded anywhere.
/// The persisted preference value keeps the same `avatars/<file>` shape used
/// on native platforms so the rest of the code stays platform-agnostic.
class AvatarStorePlatformImpl implements AvatarStorePlatform {
  AvatarStorePlatformImpl({Box<Uint8List>? box}) : _boxOverride = box;

  static const String boxName = 'Avatar_Blob_Box';

  final Box<Uint8List>? _boxOverride;
  Future<Box<Uint8List>>? _boxFuture;

  Future<Box<Uint8List>> get _box =>
      _boxOverride != null ? Future.value(_boxOverride) : (_boxFuture ??= Hive.openBox<Uint8List>(boxName));

  @override
  Future<void> write(String fileName, Uint8List bytes) async {
    try {
      final box = await _box;
      await box.put(fileName, bytes);
    } catch (e) {
      if (e is cottonException) rethrow;
      throw cottonException('Could not store the avatar in local browser storage', e);
    }
  }

  @override
  Future<Uint8List?> read(String fileName) async {
    try {
      final box = await _box;
      return box.get(fileName);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String fileName) async {
    try {
      final box = await _box;
      await box.delete(fileName);
    } catch (_) {
      // Best effort cleanup.
    }
  }

  @override
  Future<void> deleteAllExcept(String? keepFileName) async {
    try {
      final box = await _box;
      final stale = box.keys.where((key) => key != keepFileName).toList();
      for (final key in stale) {
        await box.delete(key);
      }
    } catch (_) {
      // Best effort cleanup.
    }
  }

  @override
  Future<ImageProvider?> resolveFile(String fileName) async {
    final bytes = await read(fileName);
    if (bytes == null || bytes.isEmpty) return null;
    return MemoryImage(bytes);
  }

  @override
  Future<Uint8List> readFile(String sourcePath) {
    throw cottonException(
      'Web builds read picked images from memory, not from a file path '
      '("$sourcePath" cannot be opened).',
    );
  }
}
