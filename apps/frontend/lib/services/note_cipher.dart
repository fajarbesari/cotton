import 'package:cryptography/cryptography.dart';

/// The ciphers for notes and the names they are stored and synced under.
extension CipherX on Cipher {
  /// Not taken from the class name, which release web builds shorten to
  /// something like `minified:Zd`, different in every build.
  String get name => switch (this) {
    AesGcm() => 'AesGcm',
    Xchacha20() => 'Xchacha20',
    Chacha20() => 'Chacha20',
    _ => throw UnsupportedError('Unknown cipher'),
  };

  static Cipher fromName(String name) {
    final normalized = name.replaceAll('Dart', '').replaceAll('Browser', '');
    switch (normalized) {
      case 'AesGcm':
        return AesGcm.with128bits();
      case 'Chacha20':
        return Chacha20.poly1305Aead();
      case 'Xchacha20':
        return Xchacha20.poly1305Aead();
      default:
        throw UnsupportedError('Unknown cipher: $name');
    }
  }

  static List<Cipher> get ciphers => [
    AesGcm.with128bits(),
    Chacha20.poly1305Aead(),
    Xchacha20.poly1305Aead(),
  ];

  /// Whether an earlier web release stored a shortened class name.
  static bool isShortened(String name) => name.startsWith('minified:');

  /// The real name of the cipher of a stored note. A shortened name says
  /// nothing, but no two ciphers share both the key and the nonce length.
  static String repairName(
    String name, {
    required int? keyLength,
    required int nonceLength,
  }) {
    if (!isShortened(name)) return name;
    for (final cipher in ciphers) {
      if (cipher.secretKeyLength == keyLength &&
          cipher.nonceLength == nonceLength) {
        return cipher.name;
      }
    }
    return name;
  }
}
