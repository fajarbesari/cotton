import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../core/exceptions/crypnote_exception.dart';
import '../core/locator_service.dart';
import '../features/crypnote/domain/entities/encryptbox.dart';
import 'preferences.dart';

class EncryptorService {
  final Preferences _prefs = locator<Preferences>();
  final SecretKeyHelper secretKeyHelper = locator<SecretKeyHelper>();

  Cipher? _algorithm;
  SecretKey? _secretKey;
  List<int>? _modifiedKey;

  bool get isInitialized => _algorithm != null && _secretKey != null;

  Cipher get algorithm {
    final value = _algorithm;
    if (value == null) {
      throw StateError('EncryptorService not initialized. Call ensureInitialized() first.');
    }
    return value;
  }

  SecretKey get secretKey {
    final value = _secretKey;
    if (value == null) {
      throw StateError('EncryptorService not initialized. Call ensureInitialized() first.');
    }
    return value;
  }

  List<int>? get modifiedKey => _modifiedKey;
  set modifiedKey(List<int>? value) => _modifiedKey = value;

  static const String cipherKey = 'CIPHER_KEY';
  static const String secretKeyKey = 'SECRET_KEY';

  List<Cipher> get ciphers => CipherX.ciphers;

  Future<void> ensureInitialized() => _ensureInitialized();

  Future<void> initialize() async {
    final stored = await Future.wait<String?>([
      _prefs.get(cipherKey),
      _prefs.get(secretKeyKey),
    ]);

    final storedCipherName = stored[0];
    final storedSecret = stored[1];

    if (storedCipherName == null || storedCipherName.isEmpty || storedSecret == null || storedSecret.isEmpty) {
      final defaultAlgorithm = AesGcm.with128bits();
      final defaultSecret = await secretKeyHelper.createSecretKey();
      await setConfig(algorithm: defaultAlgorithm, secretKey: defaultSecret);
      return;
    }

    _algorithm = CipherX.fromName(storedCipherName);
    _secretKey = SecretKeyX.fromName(storedSecret);
  }

  /// Backward-compatible accessor used by existing controllers.
  Future<List<dynamic>> get() async {
    await _ensureInitialized();
    return [algorithm, secretKey];
  }

  Future<void> setConfig({required Cipher algorithm, required SecretKey secretKey}) async {
    _algorithm = algorithm;
    _secretKey = secretKey;
    final encodedSecret = await secretKey.asString;
    await Future.wait([
      _prefs.send(cipherKey, algorithm.name),
      _prefs.send(secretKeyKey, encodedSecret),
    ]);
  }

  Future<void> setAlgorithm(Cipher value) async {
    await _ensureInitialized();
    await setConfig(algorithm: value, secretKey: secretKey);
  }

  Future<void> setSecretKey(SecretKey value) async {
    await _ensureInitialized();
    await setConfig(algorithm: algorithm, secretKey: value);
  }

  Future<SecretBox> encrypt(String crypnote) async {
    try {
      await _ensureInitialized();
      final sc = await secretKeyHelper.keyChanger(algorithm, secretKey);
      _modifiedKey = await sc.extractBytes();

      final wand = await algorithm.newCipherWandFromSecretKey(sc);
      return await wand.encryptString(crypnote);
    } catch (e) {
      throw CryptoException('Encryption failed', e, 'crypto.encrypt_failed');
    }
  }

  Future<String> decrypt(EncryptBox encryptBox) async {
    try {
      final al = CipherX.fromName(encryptBox.algorithm);
      final wand = await al.newCipherWandFromSecretKey(
        SecretKey(encryptBox.secretKey),
      );

      return await wand.decryptString(
        SecretBox(
          encryptBox.cipherText,
          nonce: encryptBox.nonce,
          mac: Mac(encryptBox.mac),
        ),
      );
    } catch (e) {
      throw CryptoException('Decryption failed', e, 'crypto.decrypt_failed');
    }
  }

  Future<void> _ensureInitialized() async {
    if (!isInitialized) {
      await initialize();
    }
  }
}

class SecretKeyHelper {
  Future<SecretKey> createSecretKey() async {
    return SecretKeyData.random(length: 32);
  }

  Future<SecretKey> keyChanger(Cipher cipher, SecretKey secretKey) async {
    if (cipher == AesGcm.with128bits()) {
      final bytes = await secretKey.extractBytes();
      final bytes16 = bytes.sublist(0, 16);
      return SecretKey(bytes16);
    }
    return secretKey;
  }
}

enum CiphersName { aesGcm, chacha20, xchacha20 }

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

extension SecretKeyX on SecretKey {
  Future<String> get asString async => jsonEncode(await extractBytes());

  static SecretKey fromName(String name) =>
      SecretKey(List<int>.from(jsonDecode(name) as List));
}

extension SecretKeyDataX on SecretKeyData {
  static SecretKey fromBytes(List<int> bytes) => SecretKey(List<int>.from(bytes));
}
