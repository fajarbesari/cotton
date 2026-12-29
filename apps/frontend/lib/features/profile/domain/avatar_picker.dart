import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Platform-adaptive source picker for the profile avatar.
///
/// | platform        | gallery        | camera          | file              |
/// |-----------------|----------------|-----------------|-------------------|
/// | Android / iOS   | `image_picker` | `image_picker`  | falls back to gallery |
/// | Web             | `image_picker` | `null`          | `file_selector`   |
/// | Windows / Linux | `image_picker` | `null`          | `file_selector`   |
/// | macOS           | `image_picker` | `null`          | `file_selector`   |
///
/// Every method returns `null` when the user cancels or the platform does not
/// support the request — it never throws for "unsupported/cancelled". It throws
/// a [CottonException] when a file was chosen but cannot be read.
///
/// Returned values are source handles, not persisted avatars:
/// - native: a real (usually temporary) file path;
/// - web / path-less picks: a synthetic `cotton-pick:...` id whose bytes are
///   kept in [AvatarPickRegistry] until [AvatarStore.saveFromSource] consumes
///   them (the browser has no real file paths).
class AvatarPicker {
  AvatarPicker({ImagePicker? imagePicker}) : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  static const List<String> _imageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
  ];

  /// Picks an image from the gallery/photo library.
  /// Returns `null` on cancel or when the platform has no gallery picker.
  Future<String?> pickFromGallery() => _pick(ImageSource.gallery);

  /// Takes a photo with the camera.
  /// Returns `null` on platforms without a camera (web, desktop) or on
  /// cancel/unsupported — never throws.
  Future<String?> pickFromCamera() async {
    if (kIsWeb) return null;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return null;
    }
    return _pick(ImageSource.camera);
  }

  /// Opens a file dialog to choose an image file.
  /// Desktop/web use `file_selector`; on mobile it delegates to the gallery
  /// (which is the native file-picking UX there).
  Future<String?> pickFromFile() async {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      return pickFromGallery();
    }
    final XFile? file;
    try {
      file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(label: 'Images', extensions: _imageExtensions),
        ],
      );
    } catch (_) {
      // Missing plugin / unsupported platform / dialog failure.
      return null;
    }
    return _handle(file);
  }

  Future<String?> _pick(ImageSource source) async {
    try {
      final file = await _imagePicker.pickImage(source: source);
      return await _handle(file);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      // Permission denied or no handler on this platform.
      return null;
    } on UnimplementedError {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  /// Converts an `XFile` into the source handle expected by
  /// `AvatarStore.saveFromSource`.
  Future<String?> _handle(XFile? file) async {
    if (file == null) return null; // user cancelled
    if (!kIsWeb && file.path.isNotEmpty) return file.path;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      throw CottonException('Could not read the selected image', e);
    }
    if (bytes.isEmpty) {
      throw CottonException('The selected avatar image is empty');
    }
    return AvatarPickRegistry.put(bytes);
  }
}
