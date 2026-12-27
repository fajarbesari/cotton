import 'dart:io';
import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'avatar_store_platform.dart';

/// File-based avatar storage for iOS/Android/desktop:
/// `<appSupportDirectory>/avatars/<fileName>`.
class AvatarStorePlatformImpl implements AvatarStorePlatform {
  AvatarStorePlatformImpl({Future<Directory> Function()? supportDirectory})
      : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _supportDirectory;
  Future<Directory>? _avatarsDirectory;

  Future<Directory> _resolveAvatarsDirectory() =>
      _avatarsDirectory ??= _createAvatarsDirectory();

  Future<Directory> _createAvatarsDirectory() async {
    try {
      final support = await _supportDirectory();
      final dir = Directory(p.join(support.path, 'avatars'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (e) {
      if (e is CottonException) rethrow;
      throw CottonException('Could not open the local avatar directory', e);
    }
  }

  File _file(Directory dir, String fileName) => File(p.join(dir.path, fileName));

  @override
  Future<void> write(String fileName, Uint8List bytes) async {
    try {
      final dir = await _resolveAvatarsDirectory();
      await _file(dir, fileName).writeAsBytes(bytes, flush: true);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw CottonException('Could not store the avatar file', e);
    }
  }

  @override
  Future<Uint8List?> read(String fileName) async {
    try {
      final file = _file(await _resolveAvatarsDirectory(), fileName);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String fileName) async {
    try {
      final file = _file(await _resolveAvatarsDirectory(), fileName);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort: a leftover file is swept on the next save anyway.
    }
  }

  @override
  Future<void> deleteAllExcept(String? keepFileName) async {
    try {
      final dir = await _resolveAvatarsDirectory();
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name == keepFileName) continue;
        try {
          await entity.delete();
        } catch (_) {
          // Best effort cleanup.
        }
      }
    } catch (_) {
      // Directory may not exist yet — nothing to clean.
    }
  }

  @override
  Future<ImageProvider?> resolveFile(String fileName) async {
    try {
      final file = _file(await _resolveAvatarsDirectory(), fileName);
      if (!await file.exists()) return null;
      return FileImage(file);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List> readFile(String sourcePath) async {
    if (sourcePath.isEmpty) {
      throw CottonException('The selected avatar source has no file path');
    }
    final file = File(sourcePath);
    if (!await file.exists()) {
      throw CottonException(
        'The selected avatar file does not exist or was moved: $sourcePath',
      );
    }
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw CottonException('The selected avatar file is empty: $sourcePath');
      }
      return bytes;
    } on CottonException {
      rethrow;
    } catch (e) {
      throw CottonException('Could not read the selected avatar file', e);
    }
  }
}
