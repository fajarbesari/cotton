import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

import 'db.dart';

const userIdContextKey = 'cotton.userId';
const usernameContextKey = 'cotton.username';
const _pbkdf2Iterations = 120000;
const _pbkdf2KeyLen = 32;

String randomHex(int bytes) {
  final r = Random.secure();
  return List<int>.generate(bytes, (_) => r.nextInt(256))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

String hashPassword(String password, String salt) {
  // PBKDF2-HMAC-SHA256 (pure Dart). For production prefer Argon2id.
  final saltBytes = utf8.encode(salt);
  final derived = _pbkdf2HmacSha256(utf8.encode(password), saltBytes, _pbkdf2Iterations, _pbkdf2KeyLen);
  return 'pbkdf2-sha256\$$_pbkdf2Iterations\$${base64UrlEncode(saltBytes)}\$${base64UrlEncode(derived)}';
}

bool verifyPassword(String password, String salt, String stored) {
  // Backward compat for old scaffold format: sha256(salt:password)
  if (!stored.startsWith('pbkdf2-sha256\$')) {
    final bytes = utf8.encode('$salt:$password');
    return sha256.convert(bytes).toString() == stored;
  }
  final parts = stored.split('\$');
  if (parts.length != 4) return false;
  final iters = int.tryParse(parts[1]);
  if (iters == null || iters <= 0) return false;
  final saltBytes = base64Url.decode(parts[2]);
  final expected = base64Url.decode(parts[3]);
  final derived = _pbkdf2HmacSha256(utf8.encode(password), saltBytes, iters, expected.length);
  return _constantTimeEquals(derived, expected);
}

List<int> _pbkdf2HmacSha256(List<int> password, List<int> salt, int iterations, int keyLen) {
  final hmac = Hmac(sha256, password);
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

List<int> _int32Be(int i) => [(i >> 24) & 0xff, (i >> 16) & 0xff, (i >> 8) & 0xff, i & 0xff];

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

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
        return Response.unauthorized(
          jsonEncode({'error': 'Missing bearer token'}),
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final userId = db.userIdForTokenHash(hashToken(token));
      if (userId == null) {
        return Response.unauthorized(
          jsonEncode({'error': 'Invalid or expired session'}),
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final user = db.findUserById(userId);
      if (user == null) {
        return Response.unauthorized(
          jsonEncode({'error': 'Invalid session'}),
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final authed = request.change(context: {
        ...request.context,
        userIdContextKey: user.id,
        usernameContextKey: user.username,
      });
      return innerHandler(authed);
    };
  };
}

String? currentUserId(Request request) => request.context[userIdContextKey] as String?;
