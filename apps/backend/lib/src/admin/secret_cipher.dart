import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Result of decrypting an admin secret value.
class AdminSecretDecryptResult {
  const AdminSecretDecryptResult(this.value, {required this.usedFallbackKey});

  /// The decrypted plaintext (or legacy plaintext / fail-safe empty string).
  final String? value;

  /// True when decryption succeeded using a previous (non-current) key.
  /// Callers may re-encrypt and persist with the current key to complete rotation.
  final bool usedFallbackKey;
}

/// Encrypts/decrypts admin TOTP secrets at rest (AES-256-GCM).
///
/// Storage format (versioned, self-describing):
///   `v1:<base64url-no-pad(nonce[12] + ciphertext + mac[16])>`
///
/// - When an encryption key is configured, writes are always encrypted.
/// - Reads accept the v1 format (decrypted with the configured key) and legacy
///   plaintext values (returned as-is) for backward compatibility.
/// - If a value is encrypted but the key is missing or decryption fails, decrypt
///   returns an empty string (fail-safe: non-null so MFA stays "enabled" but the
///   value is not a valid TOTP secret, so verification fails closed).
class AdminSecretCipher {
  AdminSecretCipher(this._keyBytes, {List<List<int>> fallbackKeys = const []})
      : _fallbackKeys = fallbackKeys,
        _algorithm = AesGcm.with256bits();

  final List<int> _keyBytes;
  final List<List<int>> _fallbackKeys;
  final AesGcm _algorithm;

  static const _prefix = 'v1:';
  static const _nonceLength = 12;

  /// Parses ADMIN_MFA_ENCRYPTION_KEY (base64, standard or url-safe, padded or
  /// not). Must decode to exactly 32 bytes (AES-256). Returns null when [raw]
  /// is null/empty (key not configured).
  static Uint8List? parseKey(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    Uint8List bytes;
    try {
      // Accept base64url (no padding) and standard base64.
      bytes = Uint8List.fromList(base64Url.decode(base64Url.normalize(trimmed)));
    } on FormatException {
      // Try standard base64 as a fallback.
      try {
        bytes = Uint8List.fromList(base64.decode(trimmed.trim()));
      } on FormatException {
        throw const FormatException('ADMIN_MFA_ENCRYPTION_KEY is not valid base64');
      }
    }
    if (bytes.length != 32) {
      throw FormatException(
          'ADMIN_MFA_ENCRYPTION_KEY must decode to 32 bytes (got ${bytes.length})');
    }
    return bytes;
  }

  static bool isEncryptedValue(String? value) =>
      value != null && value.startsWith(_prefix);

  bool get hasFallbackKeys => _fallbackKeys.isNotEmpty;

  /// Encrypts a plaintext secret for storage. Returns a versioned ciphertext.
  /// Always uses the current (primary) key.
  Future<String> encrypt(String plaintext) async {
    final secretKey = SecretKey(_keyBytes);
    final nonce = _randomNonce();
    final box = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: secretKey,
      nonce: nonce,
    );
    // Pack as nonce + ciphertext + mac bytes.
    final packed = BytesBuilder(copy: false)
      ..add(nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return '$_prefix${base64UrlEncode(packed.toBytes())}';
  }

  /// Decrypts a stored value.
  ///
  /// - Returns null for null/empty input.
  /// - Returns the plaintext for a legacy (non-v1) value as-is.
  /// - Returns the decrypted plaintext for a v1 value.
  /// - Returns '' (fail-safe) if a v1 value cannot be decrypted (missing/wrong
  ///   key, corrupted payload). Empty string is non-null (so "MFA enabled"
  ///   state is preserved) but is not a valid TOTP secret, so verification
  ///   fails closed without throwing.
  Future<String?> decrypt(String? stored) async {
    final result = await decryptDetailed(stored);
    return result?.value;
  }

  /// Like [decrypt], but also reports whether a fallback (previous) key was
  /// used. This allows callers to opportunistically re-encrypt with the current
  /// key to complete rotation.
  Future<AdminSecretDecryptResult?> decryptDetailed(String? stored) async {
    if (stored == null || stored.isEmpty) return null;
    if (!stored.startsWith(_prefix)) {
      // Legacy plaintext (e.g. base32 TOTP secret). Return as-is.
      return AdminSecretDecryptResult(stored, usedFallbackKey: false);
    }

    final parsed = _parsePayload(stored);
    if (parsed == null) {
      return const AdminSecretDecryptResult('', usedFallbackKey: false);
    }

    // Try current key first.
    final primary = await _tryDecryptWithKey(parsed, _keyBytes);
    if (primary != null) {
      return AdminSecretDecryptResult(primary, usedFallbackKey: false);
    }

    // Try previous keys in order (rotation fallback).
    for (final key in _fallbackKeys) {
      final clear = await _tryDecryptWithKey(parsed, key);
      if (clear != null) {
        return AdminSecretDecryptResult(clear, usedFallbackKey: true);
      }
    }

    // Wrong key, corrupted payload, or decode error: fail safe.
    return const AdminSecretDecryptResult('', usedFallbackKey: false);
  }

  _ParsedPayload? _parsePayload(String stored) {
    try {
      final payloadB64 = stored.substring(_prefix.length);
      final packed =
          Uint8List.fromList(base64Url.decode(base64Url.normalize(payloadB64)));
      // nonce (12) + mac (16) + at least 0 cipher bytes
      const macLength = 16;
      if (packed.length < _nonceLength + macLength) {
        return null;
      }
      final nonce = packed.sublist(0, _nonceLength);
      final macBytes = packed.sublist(packed.length - macLength);
      final cipherText = packed.sublist(_nonceLength, packed.length - macLength);
      return _ParsedPayload(
          nonce: nonce, macBytes: macBytes, cipherText: cipherText);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _tryDecryptWithKey(_ParsedPayload payload, List<int> key) async {
    try {
      final secretKey = SecretKey(key);
      final box = SecretBox(payload.cipherText,
          nonce: payload.nonce, mac: Mac(payload.macBytes));
      final clear = await _algorithm.decrypt(box, secretKey: secretKey);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  static List<int> _randomNonce() {
    final rng = Random.secure();
    return List<int>.generate(_nonceLength, (_) => rng.nextInt(256));
  }
}

class _ParsedPayload {
  const _ParsedPayload(
      {required this.nonce, required this.macBytes, required this.cipherText});
  final List<int> nonce;
  final List<int> macBytes;
  final List<int> cipherText;
}

/// Helper that applies optional encryption based on config.
///
/// - If [cipher] is null, values are stored/returned as plaintext (dev/compat).
/// - If [cipher] is non-null, values are encrypted on write and decrypted on read.
class MaybeAdminSecretCipher {
  MaybeAdminSecretCipher(this._cipher);

  final AdminSecretCipher? _cipher;

  bool get isEnabled => _cipher != null;
  bool get hasFallbackKeys => _cipher?.hasFallbackKeys ?? false;

  Future<String?> encryptForStore(String? plaintext) async {
    if (plaintext == null) return null;
    final c = _cipher;
    if (c == null) return plaintext;
    return c.encrypt(plaintext);
  }

  Future<String?> decryptFromStore(String? stored) async {
    final res = await decryptFromStoreDetailed(stored);
    return res?.value;
  }

  /// Decrypts and reports whether the value should be re-encrypted with the
  /// current key (i.e. it was decrypted using a previous/fallback key).
  Future<AdminSecretDecryptResult?> decryptFromStoreDetailed(String? stored) async {
    if (stored == null) return null;
    final c = _cipher;
    if (c == null) {
      // No key configured. If the value is encrypted, we cannot decrypt it:
      // fail safe (empty string keeps MFA-enabled state but breaks verification).
      if (AdminSecretCipher.isEncryptedValue(stored)) {
        return const AdminSecretDecryptResult('', usedFallbackKey: false);
      }
      return AdminSecretDecryptResult(stored, usedFallbackKey: false);
    }
    return c.decryptDetailed(stored);
  }
}
