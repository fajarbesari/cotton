import 'dart:typed_data';

import 'package:flutter/painting.dart';

/// Platform-specific storage backend for custom avatar files.
///
/// Non-web platforms keep files under `<appSupportDirectory>/avatars/`;
/// web has no file system, so bytes are persisted in a dedicated Hive box.
/// Exactly one implementation (io / web / stub) is selected through a
/// conditional import in `avatar_store.dart`.
abstract class AvatarStorePlatform {
  /// Writes [bytes] as `avatars/[fileName]`, creating the container if needed.
  Future<void> write(String fileName, Uint8List bytes);

  /// Reads `avatars/[fileName]`; `null` when the file does not exist.
  Future<Uint8List?> read(String fileName);

  /// Deletes `avatars/[fileName]` if present. Never throws.
  Future<void> delete(String fileName);

  /// Deletes every stored avatar file except [keepFileName] (`null` keeps
  /// nothing). Used so replaced avatars never pile up on disk. Never throws.
  Future<void> deleteAllExcept(String? keepFileName);

  /// Resolves `avatars/[fileName]` to an [ImageProvider], or `null` when the
  /// file is missing.
  Future<ImageProvider?> resolveFile(String fileName);

  /// Reads an arbitrary source path chosen by the user (picker output).
  /// Throws `cottonException` when the path does not exist or is unreadable.
  Future<Uint8List> readFile(String sourcePath);
}
