import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Local-only E2E key envelope helpers.
///
/// - AMK (Account Master Key): random 32 bytes, generated on-device.
/// - KEK_pw: derived from the user's password using PBKDF2-HMAC-SHA256.
/// - wrapped AMK: AES-256-GCM(KEK_pw, AMK) stored on server as ciphertext+meta.
/// - wrapped DEK: AES-256-GCM(AMK, per-note secretKey) stored with encryptbox row.
///
/// SECURITY: This class never performs network I/O and never logs secrets.
class KeyEnvelopeService {
  KeyEnvelopeService({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  static const int amkLength = 32;
  static const int saltLength = 16;
  static const int nonceLength = 12; // AES-GCM standard nonce

  static const String kdfName = 'pbkdf2-hmac-sha256';
  static const String wrapAlg = 'aes-256-gcm';
  static const int defaultIterations = 210000;
  static const int defaultBits = 256;

  List<int> generateAmk() => _randomBytes(amkLength);
  String generateSaltB64() => base64Encode(_randomBytes(saltLength));

  Map<String, dynamic> defaultKdfParams() => {
        'iterations': defaultIterations,
        'bits': defaultBits,
        'hash': 'SHA-256',
      };

  /// Derive a KEK from password + salt using PBKDF2-HMAC-SHA256.
  Future<SecretKey> deriveKek({
    required String password,
    required String saltB64,
    required Map<String, dynamic> kdfParams,
  }) async {
    final iterations = (kdfParams['iterations'] as num?)?.toInt() ?? defaultIterations;
    final bits = (kdfParams['bits'] as num?)?.toInt() ?? defaultBits;
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: bits,
    );
    final salt = base64Decode(saltB64);
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
  }

  /// Wrap (encrypt) the AMK with a password-derived KEK. Output is base64 fields.
  Future<WrappedBlob> wrapAmk({
    required List<int> amkBytes,
    required SecretKey kek,
  }) async {
    return _encryptBytes(plainBytes: amkBytes, secretKey: kek);
  }

  /// Unwrap (decrypt) AMK using KEK. Returns raw AMK bytes.
  Future<List<int>> unwrapAmk({
    required WrappedBlob wrapped,
    required SecretKey kek,
  }) async {
    return _decryptBytes(wrapped: wrapped, secretKey: kek);
  }

  /// Wrap a per-note DEK (local secretKey bytes) with the AMK.
  Future<WrappedBlob> wrapDek({
    required List<int> dekBytes,
    required List<int> amkBytes,
  }) async {
    return _encryptBytes(
      plainBytes: dekBytes,
      secretKey: SecretKey(amkBytes),
    );
  }

  /// Unwrap a per-note DEK using the AMK. Returns raw DEK bytes.
  Future<List<int>> unwrapDek({
    required WrappedBlob wrapped,
    required List<int> amkBytes,
  }) async {
    return _decryptBytes(
      wrapped: wrapped,
      secretKey: SecretKey(amkBytes),
    );
  }

  /// Encrypts a profile setting with the AMK. [context] names the setting, so
  /// that the server cannot pass one off as another.
  Future<WrappedBlob> seal({
    required List<int> plainBytes,
    required List<int> amkBytes,
    required String context,
  }) => _encryptBytes(
    plainBytes: plainBytes,
    secretKey: SecretKey(amkBytes),
    aad: utf8.encode(context),
  );

  /// Decrypts what [seal] encrypted for the same [context].
  Future<List<int>> open({
    required WrappedBlob sealed,
    required List<int> amkBytes,
    required String context,
  }) => _decryptBytes(
    wrapped: sealed,
    secretKey: SecretKey(amkBytes),
    aad: utf8.encode(context),
  );

  Future<WrappedBlob> _encryptBytes({
    required List<int> plainBytes,
    required SecretKey secretKey,
    List<int> aad = const [],
  }) async {
    final algo = AesGcm.with256bits();
    final nonce = _randomBytes(nonceLength);
    final box = await algo.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );
    return WrappedBlob(
      nonceB64: base64Encode(box.nonce),
      cipherTextB64: base64Encode(box.cipherText),
      macB64: base64Encode(box.mac.bytes),
    );
  }

  Future<List<int>> _decryptBytes({
    required WrappedBlob wrapped,
    required SecretKey secretKey,
    List<int> aad = const [],
  }) async {
    final algo = AesGcm.with256bits();
    final box = SecretBox(
      base64Decode(wrapped.cipherTextB64),
      nonce: base64Decode(wrapped.nonceB64),
      mac: Mac(base64Decode(wrapped.macB64)),
    );
    final clear = await algo.decrypt(box, secretKey: secretKey, aad: aad);
    return List<int>.from(clear);
  }

  List<int> _randomBytes(int length) =>
      List<int>.generate(length, (_) => _random.nextInt(256), growable: false);
}

class WrappedBlob {
  const WrappedBlob({
    required this.nonceB64,
    required this.cipherTextB64,
    required this.macB64,
  });

  final String nonceB64;
  final String cipherTextB64;
  final String macB64;

  Map<String, String> toJson() => {
        'nonce': nonceB64,
        'cipherText': cipherTextB64,
        'mac': macB64,
      };

  static WrappedBlob? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final nonce = json['nonce'];
    final cipher = json['cipherText'];
    final mac = json['mac'];
    if (nonce is! String || cipher is! String || mac is! String) return null;
    if (nonce.isEmpty || cipher.isEmpty || mac.isEmpty) return null;
    return WrappedBlob(nonceB64: nonce, cipherTextB64: cipher, macB64: mac);
  }
}

/// In-memory + secure-storage representation of an unlocked AMK (local only).
class UnlockedAmk {
  const UnlockedAmk({required this.amkBytes, required this.version});
  final List<int> amkBytes;
  final int version;

  String toB64() => base64Encode(amkBytes);

  static UnlockedAmk? fromB64(String? b64, {int version = 1}) {
    if (b64 == null || b64.isEmpty) return null;
    try {
      final bytes = base64Decode(b64);
      if (bytes.isEmpty) return null;
      return UnlockedAmk(amkBytes: List<int>.from(bytes), version: version);
    } catch (_) {
      return null;
    }
  }
}
