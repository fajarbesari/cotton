import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:hashlib/hashlib.dart';
import 'package:shelf/shelf.dart';

import 'db.dart';
import 'http.dart';

const userIdContextKey = 'cotton.userId';
const usernameContextKey = 'cotton.username';
const sessionIdContextKey = 'cotton.sessionId';

// --- Password hashing ---
// Final KDF: Argon2id (PHC-encoded, self-describing params = versioned).
// Legacy verification supported for migration:
// - "pbkdf2-sha256$<iters>$<saltB64>$<hashB64>" (previous scaffold)
// - raw hex sha256(salt:password) (oldest scaffold)
// On successful legacy login the caller should rehash to Argon2id.

// OWASP-aligned minimum for Argon2id; encoded in the PHC string so future
// changes are automatically versioned and old hashes still verify.
const _argon2MemorySizeKB = 19456; // 19 MiB
const _argon2Iterations = 2;
const _argon2Parallelism = 1;
const _argon2HashLength = 32;

final Random _rng = Random.secure();

String randomHex(int bytes) {
  return List<int>.generate(bytes, (_) => _rng.nextInt(256))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

List<int> _randomBytes(int n) =>
    List<int>.generate(n, (_) => _rng.nextInt(256), growable: false);

/// Hashes a password with Argon2id. Returns a PHC-encoded string that includes
/// algorithm, version, params, salt, and hash (safe to store as the single
/// password_hash value; no separate salt column needed for new hashes).
String hashPassword(String password, {String? salt}) {
  // `salt` param kept for API compatibility; Argon2 uses its own random salt.
  final argon2 = Argon2(
    type: Argon2Type.argon2id,
    version: Argon2Version.v13,
    iterations: _argon2Iterations,
    parallelism: _argon2Parallelism,
    memorySizeKB: _argon2MemorySizeKB,
    hashLength: _argon2HashLength,
    salt: _randomBytes(16),
  );
  return argon2.encode(utf8.encode(password));
}

bool isArgon2Hash(String stored) => stored.startsWith(r'$argon2');

/// True when an existing hash should be upgraded to the current Argon2id params.
bool needsPasswordRehash(String stored) {
  if (!isArgon2Hash(stored)) return true;
  // If params changed, rehash. Argon2.fromEncoded parses the stored params; we
  // compare by re-encoding policy: easiest is to check the encoded prefix.
  try {
    // Verify structural validity; if it parses, consider rehash only when our
    // target params differ. We detect by building a canonical marker.
    final marker =
        'm=$_argon2MemorySizeKB,t=$_argon2Iterations,p=$_argon2Parallelism';
    return !stored.contains('\$$marker\$');
  } catch (_) {
    return true;
  }
}

bool verifyPassword(String password, String salt, String stored) {
  // Argon2id (final)
  if (isArgon2Hash(stored)) {
    try {
      return argon2Verify(stored, utf8.encode(password));
    } catch (_) {
      return false;
    }
  }

  // Legacy PBKDF2-HMAC-SHA256: pbkdf2-sha256$iters$saltB64$hashB64
  if (stored.startsWith('pbkdf2-sha256\$')) {
    final parts = stored.split('\$');
    if (parts.length != 4) return false;
    final iters = int.tryParse(parts[1]);
    if (iters == null || iters <= 0) return false;
    final saltBytes = base64Url.decode(parts[2]);
    final expected = base64Url.decode(parts[3]);
    final derived = _pbkdf2HmacSha256(
        utf8.encode(password), saltBytes, iters, expected.length);
    return _constantTimeEquals(derived, expected);
  }

  // Oldest legacy: sha256("salt:password") hex
  final bytes = utf8.encode('$salt:$password');
  final digest = crypto.sha256.convert(bytes).toString();
  return _constantTimeEquals(utf8.encode(digest), utf8.encode(stored));
}

List<int> _pbkdf2HmacSha256(
    List<int> password, List<int> salt, int iterations, int keyLen) {
  final hmac = crypto.Hmac(crypto.sha256, password);
  final blocks = (keyLen / 32).ceil();
  final out = <int>[];
  for (var block = 1; block <= blocks; block++) {
    var u = hmac.convert([...salt, ..._int32Be(block)]).bytes;
    final t = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.addAll(t);
  }
  return out.sublist(0, keyLen);
}

List<int> _int32Be(int i) =>
    [(i >> 24) & 0xff, (i >> 16) & 0xff, (i >> 8) & 0xff, i & 0xff];

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

String hashToken(String token) =>
    crypto.sha256.convert(utf8.encode(token)).toString();

String? bearerToken(Request request) {
  final auth = request.headers['authorization'] ?? '';
  if (!auth.startsWith('Bearer ')) return null;
  final token = auth.substring(7).trim();
  return token.isEmpty ? null : token;
}

Middleware requireAuth(AppDb db) {
  return (Handler innerHandler) {
    return (Request request) async {
      final token = bearerToken(request);
      if (token == null) {
        return jsonResponse(
          {'error': 'Missing bearer token', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      final session = db.sessionForTokenHash(hashToken(token));
      if (session == null) {
        return jsonResponse(
          {'error': 'Invalid or expired session', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      final user = db.findUserById(session.userId);
      if (user == null) {
        return jsonResponse(
          {'error': 'Invalid session', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      if (user.isDisabled) {
        // Defense in depth: disable should have revoked sessions, but enforce anyway.
        return jsonResponse(
          {'error': 'Account disabled', 'code': 'account_disabled'},
          statusCode: 403,
        );
      }
      final authed = request.change(context: {
        ...request.context,
        userIdContextKey: user.id,
        usernameContextKey: user.username,
        sessionIdContextKey: session.id,
      });
      return innerHandler(authed);
    };
  };
}

String? currentUserId(Request request) =>
    request.context[userIdContextKey] as String?;
String? currentSessionId(Request request) =>
    request.context[sessionIdContextKey] as String?;
