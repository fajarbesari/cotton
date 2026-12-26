import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:image/image.dart' as img;

/// Result of compressing a picked avatar before it is written to disk.
class CompressedAvatar {
  const CompressedAvatar({required this.bytes, required this.extension});

  /// Encoded image bytes (JPEG or PNG).
  final Uint8List bytes;

  /// File extension without dot: `jpg` or `png`.
  final String extension;
}

/// Pure-Dart avatar compression: resize + encode so the stored file stays
/// small and bounded regardless of platform (mobile, desktop, web, tests).
///
/// Rules:
/// - longest side is capped at [maxSide] (512px), never upscaled;
/// - images without real transparency are encoded as JPEG (quality starts at
///   [jpegQuality] 85 and is lowered until the file fits [targetBytes]);
/// - images that actually use transparency keep a `.png` so the avatar does
///   not lose its alpha channel (the PNG size target is best-effort).
class AvatarCompressor {
  AvatarCompressor._();

  static const int maxSide = 512;
  static const int targetBytes = 200 * 1024;
  static const int jpegQuality = 85;
  static const List<int> _jpegQualitySteps = [85, 75, 65, 55];
  static const List<int> _sizeSteps = [512, 384, 288];

  /// Compresses raw [source] bytes of an image file.
  ///
  /// Throws `cottonException` when the bytes cannot be decoded as an image.
  static CompressedAvatar compress(Uint8List source) {
    final decoded = img.decodeImage(source);
    if (decoded == null) {
      throw cottonException('The selected file is not a readable image');
    }

    final base = _downscale(decoded, maxSide);

    if (_hasTransparency(base)) {
      return CompressedAvatar(bytes: img.encodePng(base), extension: 'png');
    }

    Uint8List? largest;
    for (final side in _sizeSteps) {
      final candidate = side == _sizeSteps.first ? base : _downscale(base, side);
      for (final quality in _jpegQualitySteps) {
        final encoded = img.encodeJpg(candidate, quality: quality);
        if (encoded.length <= targetBytes) {
          return CompressedAvatar(bytes: encoded, extension: 'jpg');
        }
        largest = encoded;
      }
    }

    // Extremely noisy source: keep the smallest result produced rather than
    // failing — still bounded by maxSide.
    return CompressedAvatar(bytes: largest!, extension: 'jpg');
  }
  /// Never upscales; only shrinks the longest side to [side].
  static img.Image _downscale(img.Image source, int side) {
    final longest = source.width > source.height ? source.width : source.height;
    if (longest <= side) return source;
    final scale = side / longest;
    return img.copyResize(
      source,
      width: (source.width * scale).round(),
      height: (source.height * scale).round(),
      interpolation: img.Interpolation.average,
    );
  }

  /// True when any pixel is not fully opaque (checked on the alpha channel
  /// when the format carries one).
  static bool _hasTransparency(img.Image image) {
    if (!image.hasAlpha) return false;
    for (final pixel in image) {
      if (pixel.a < 255) return true;
    }
    return false;
  }
}
