import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class PasswordHash {
  final String encoded;
  final String salt;
  final String hash;

  const PasswordHash({required this.encoded, required this.salt, required this.hash});
}

class Tokenize {
  static final Argon2id _algorithm = Cryptography.instance.argon2id(
    memory: 19,
    parallelism: 1,
    iterations: 2,
    hashLength: 20,
  );

  static const String _v2Prefix = 'v2';

  /// Creates a new versioned password hash with a random per-user salt.
  static Future<PasswordHash> create(String password) async {
    if (password.isEmpty) {
      throw ArgumentError('password must not be empty');
    }
    final salt = _randomSalt();
    final hash = await _deriveHex(password: password, nonce: salt);
    final encoded = '$_v2Prefix\$${base64UrlEncode(salt)}\$$hash';
    return PasswordHash(encoded: encoded, salt: base64UrlEncode(salt), hash: hash);
  }

  /// Verifies [password] against an encoded hash.
  /// Supports:
  /// - v2: random-salt format (`v2$<saltB64Url>$<hex>`)
  /// - legacy-mid: deterministic password-derived nonce (40-hex)
  /// - legacy-old: original fixed nonce using jsonEncode(login) payload (40-hex)
  static Future<bool> verify(
    String password, {
    required String encoded,
    List<String> legacyPayloads = const [],
  }) async {
    if (password.isEmpty || encoded.isEmpty) return false;

    if (encoded.startsWith('$_v2Prefix\$')) {
      return _verifyV2(password, encoded);
    }

    // Legacy 40-char hex hashes (ambiguous): try mid then old payload variants.
    final mid = await _deriveLegacyMid(password);
    if (_constantTimeEquals(mid, encoded)) return true;

    for (final payload in legacyPayloads) {
      if (payload.isEmpty) continue;
      final old = await _deriveLegacyOld(payload);
      if (_constantTimeEquals(old, encoded)) return true;
    }

    return false;
  }

  static bool isV2(String encoded) => encoded.startsWith('$_v2Prefix\$');

  /// Backward-compatible helper (legacy-mid derivation). Prefer [create]/[verify].
  static Future<String> generate(String password) async {
    if (password.isEmpty) {
      throw ArgumentError('password must not be empty');
    }
    return _deriveLegacyMid(password);
  }

  static Future<bool> _verifyV2(String password, String encoded) async {
    final parts = encoded.split('\$');
    if (parts.length != 3) return false;
    try {
      final salt = base64Url.decode(base64Url.normalize(parts[1]));
      final expected = parts[2];
      final actual = await _deriveHex(password: password, nonce: salt);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  static Future<String> _deriveHex({required String password, required List<int> nonce}) async {
    final secretKey = await _algorithm.deriveKeyFromPassword(
      password: password,
      nonce: nonce,
    );
    final bytes = await secretKey.extractBytes();
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<String> _deriveLegacyMid(String password) async {
    final nonce = _nonceFromPassword(password);
    return _deriveHex(password: password, nonce: nonce);
  }

  static Future<String> _deriveLegacyOld(String loginPayload) async {
    // Original implementation used fixed nonce and derived from jsonEncode(login).
    final nonce = List<int>.generate(10, (a) => a * 3 + 64);
    final secretKey = await _algorithm.deriveKeyFromPassword(
      password: loginPayload,
      nonce: nonce,
    );
    final bytes = await secretKey.extractBytes();
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static List<int> _nonceFromPassword(String password) {
    final bytes = utf8.encode(password);
    // Deterministic 16-byte nonce derived from password bytes (legacy-mid).
    return List<int>.generate(16, (i) => bytes[i % bytes.length] ^ (i * 31));
  }

  static List<int> _randomSalt({int length = 16}) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }
}
