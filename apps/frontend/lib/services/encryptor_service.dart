import 'package:cryptography/cryptography.dart';

import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import '../features/cotton/domain/entities/encryptbox.dart';
import 'note_key_vault.dart';
import 'preferences.dart';
import 'sqflite_service.dart';

/// An encrypted note and everything needed to open it again on this device.
class EncryptedNote {
  const EncryptedNote({
    required this.algorithm,
    required this.box,
    required this.wrappedKey,
  });

  final String algorithm;
  final SecretBox box;
  final String wrappedKey;
}

/// Encrypts and decrypts notes. New notes use the chosen [algorithm]; existing
/// ones keep the algorithm they were encrypted with.
class EncryptorService {
  final Preferences _prefs = locator<Preferences>();
  final NoteKeyVault _vault = locator<NoteKeyVault>();

  static const String cipherKey = 'CIPHER_KEY';

  /// Where older releases kept their single key, readable by anyone with the
  /// file. Only the migration still uses it.
  static const String oldSecretKeyKey = 'SECRET_KEY';

  static Cipher get defaultAlgorithm => Xchacha20.poly1305Aead();

  Cipher? _algorithm;

  bool get isInitialized => _algorithm != null;

  Cipher get algorithm {
    final value = _algorithm;
    if (value == null) {
      throw StateError('EncryptorService not initialized. Call ensureInitialized() first.');
    }
    return value;
  }

  List<Cipher> get ciphers => CipherX.ciphers;

  Future<void> ensureInitialized() async {
    if (isInitialized) return;
    final stored = await _prefs.get(cipherKey);
    if (stored == null || stored.isEmpty) {
      await setAlgorithm(defaultAlgorithm);
    } else {
      _algorithm = CipherX.fromName(stored);
    }
  }

  Future<void> setAlgorithm(Cipher value) async {
    _algorithm = value;
    await _prefs.send(cipherKey, value.name);
  }

  /// Encrypts [plainText] with a new random key, used for nothing else.
  Future<EncryptedNote> encrypt(String plainText, {required int userId}) async {
    try {
      await ensureInitialized();
      final cipher = algorithm;
      final key = SecretKeyData.random(length: cipher.secretKeyLength);
      final wand = await cipher.newCipherWandFromSecretKey(key);
      final box = await wand.encryptString(plainText);
      final db = await locator<SqfliteService>().initialize();
      return EncryptedNote(
        algorithm: cipher.name,
        box: box,
        wrappedKey: await _vault.wrap(db, userId, key.bytes),
      );
    } catch (e) {
      throw CryptoException('Encryption failed', e, 'crypto.encrypt_failed');
    }
  }

  Future<String> decrypt(EncryptBox encryptBox) async {
    try {
      final wrappedKey = encryptBox.wrappedKey;
      final key = wrappedKey == null
          ? encryptBox.secretKey
          : await _vault.unwrap(encryptBox.userId, wrappedKey);
      final cipher = CipherX.fromName(encryptBox.algorithm);
      final wand = await cipher.newCipherWandFromSecretKey(SecretKey(key));

      return await wand.decryptString(
        SecretBox(
          encryptBox.cipherText,
          nonce: encryptBox.nonce,
          mac: Mac(encryptBox.mac),
        ),
      );
    } on NoteKeyUnavailableException {
      rethrow;
    } catch (e) {
      throw CryptoException('Decryption failed', e, 'crypto.decrypt_failed');
    }
  }
}

extension CipherX on Cipher {
  String get name => toString()
      .split(RegExp(r'[(.]'))
      .first
      .replaceAll('Dart', '')
      .replaceAll('Browser', '');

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
}
