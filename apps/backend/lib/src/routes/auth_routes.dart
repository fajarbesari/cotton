import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../http.dart';

/// Auth routes (DB-backed).
///
/// NOTE: Ciphertext-only app. Backend must NOT receive/store plaintext note
/// bodies, PINs, or raw decryption secret keys.
void registerAuthRoutes(Router router, AppDb db) {
  Map<String, dynamic> issueTokens(AuthUserRecord user) {
    final access = randomHex(32);
    final refresh = randomHex(32);
    db.createSession(tokenHash: hashToken(access), userId: user.id);
    db.createRefreshToken(tokenHash: hashToken(refresh), userId: user.id);
    return {
      'ok': true,
      'user': {'id': user.id, 'username': user.username},
      'token': access, // backward compat
      'accessToken': access,
      'refreshToken': refresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
    };
  }

  router.post('/api/auth/register', (Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    final username = body['username'];
    final password = body['password'];
    if (username is! String || username.trim().isEmpty) {
      return badRequest('username is required');
    }
    if (password is! String || password.length < 8) {
      return badRequest('password is required (min 8 chars)');
    }
    final normalized = username.trim().toLowerCase();
    if (db.findUserByUsername(normalized) != null) {
      return jsonResponse({'error': 'Username already exists'}, statusCode: 409);
    }

    final salt = randomHex(16);
    final user = AuthUserRecord(
      id: randomHex(16),
      username: normalized,
      salt: salt,
      passwordHash: hashPassword(password, salt),
    );
    db.createUser(user);
    return jsonResponse(issueTokens(user), statusCode: 201);
  });

  router.post('/api/auth/login', (Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    final username = body['username'];
    final password = body['password'];
    if (username is! String || username.trim().isEmpty) {
      return badRequest('username is required');
    }
    if (password is! String || password.isEmpty) {
      return badRequest('password is required');
    }
    final normalized = username.trim().toLowerCase();
    final record = db.findUserByUsername(normalized);
    if (record == null || !verifyPassword(password, record.salt, record.passwordHash)) {
      return jsonResponse({'error': 'Invalid credentials'}, statusCode: 401);
    }
    return jsonResponse(issueTokens(record));
  });

  router.post('/api/auth/refresh', (Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final refresh = body['refreshToken'];
    if (refresh is! String || refresh.isEmpty) {
      return badRequest('refreshToken is required');
    }
    final oldHash = hashToken(refresh);
    final userId = db.userIdForRefreshTokenHash(oldHash);
    if (userId == null) {
      return jsonResponse({'error': 'Invalid or expired refresh token'}, statusCode: 401);
    }
    final user = db.findUserById(userId);
    if (user == null) {
      return jsonResponse({'error': 'Invalid session'}, statusCode: 401);
    }
    final access = randomHex(32);
    final newRefresh = randomHex(32);
    final newRefreshHash = hashToken(newRefresh);
    db.revokeRefreshToken(oldHash, replacedBy: newRefreshHash);
    db.createSession(tokenHash: hashToken(access), userId: user.id);
    db.createRefreshToken(tokenHash: newRefreshHash, userId: user.id);
    return jsonResponse({
      'ok': true,
      'token': access,
      'accessToken': access,
      'refreshToken': newRefresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
    });
  });

  router.post('/api/auth/logout', (Request request) async {
    final token = bearerToken(request);
    if (token != null) db.deleteSession(hashToken(token));
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } catch (_) {
      body = <String, dynamic>{};
    }
    final refresh = body['refreshToken'];
    if (refresh is String && refresh.isNotEmpty) {
      db.revokeRefreshToken(hashToken(refresh));
    }
    return jsonResponse({'ok': true});
  });
}
