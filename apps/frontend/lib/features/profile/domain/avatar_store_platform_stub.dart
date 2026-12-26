import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'avatar_store_platform.dart';

/// Fallback used when neither `dart:io` nor web libraries are available.
class AvatarStorePlatformImpl implements AvatarStorePlatform {
  Never _unsupported() =>
      throw UnsupportedError('Custom avatar files are not supported on this platform');

  @override
  Future<void> write(String fileName, Uint8List bytes) async => _unsupported();

  @override
  Future<Uint8List?> read(String fileName) async => _unsupported();

  @override
  Future<void> delete(String fileName) async => _unsupported();

  @override
  Future<void> deleteAllExcept(String? keepFileName) async => _unsupported();

  @override
  Future<ImageProvider?> resolveFile(String fileName) async => _unsupported();

  @override
  Future<Uint8List> readFile(String sourcePath) async => _unsupported();
}
