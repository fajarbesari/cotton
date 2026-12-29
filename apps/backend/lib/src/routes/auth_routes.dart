import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../email.dart';
import '../email_verification.dart';
import '../http.dart';

/// Auth routes (DB-backed).
///
/// NOTE: Ciphertext-only app. Backend must NOT receive/store plaintext note
/// bodies, PINs, or raw decryption secret keys.
///
/// With [verification], a new account exists only after the code sent to its
/// email address is confirmed. Without it, registering creates it at once.
void registerAuthRoutes(Router router, AppDb db,
    {EmailVerification? verification}) {
  Map<String, dynamic> issueTokens(
    AuthUserRecord user, {
    String? deviceId,
    String? deviceName,
    String? existingSessionId,
  }) {
    final sessionId = existingSessionId ?? randomHex(16);
    final access = randomHex(32);
    final refresh = randomHex(32);
    db.createSession(
      sessionId: sessionId,
      tokenHash: hashToken(access),
      userId: user.id,
      deviceId: deviceId,
      deviceName: deviceName,
    );
    db.createRefreshToken(
      tokenHash: hashToken(refresh),
      userId: user.id,
      sessionId: sessionId,
      deviceId: deviceId,
    );
    return {
      'ok': true,
      'user': {
        'id': user.id,
        // Null for accounts from before email sign-in.
        'email': normalizeEmail(user.username),
        'username': user.username, // for older apps
      },
      'session': {
        'id': sessionId,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceName != null) 'deviceName': deviceName,
      },
      'token': access, // backward compat
      'accessToken': access,
      'refreshToken': refresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
    };
  }

  // Older apps send the email as `username`.
  String? identifier(Map<String, dynamic> body) {
    final value = body['email'] ?? body['username'];
    return value is String && value.trim().isNotEmpty ? value : null;
  }

  String? optString(Map<String, dynamic> body, String key, {int maxLen = 128}) {
    final v = body[key];
    if (v == null) return null;
    if (v is! String) throw FormatException('$key must be a string');
    final t = v.trim();
    if (t.isEmpty) return null;
    if (t.length > maxLen) throw FormatException('$key is too long');
    return t;
  }

  Response refusal(VerificationException e) {
    final wait = e.retryAfter;
    final seconds = wait == null ? null : (wait.inMilliseconds / 1000).ceil();
    return jsonResponse(
      {
        'error': e.message,
        'code': e.code,
        if (seconds != null) 'retryAfterSeconds': seconds,
      },
      statusCode: e.statusCode,
      headers: {if (seconds != null) 'retry-after': '$seconds'},
    );
  }

  Response codeSent(PendingRegistration pending) => jsonResponse({
        'ok': true,
        'verificationRequired': true,
        'verificationId': pending.id,
        'email': pending.email,
        'expiresInSeconds': EmailVerification.codeLifetime.inSeconds,
        'resendAfterSeconds': EmailVerification.resendDelay.inSeconds,
      }, statusCode: 202);

  router.post('/api/auth/register', (Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    final email = identifier(body);
    final password = body['password'];
    if (email == null) return badRequest('email is required');
    // New accounts are identified by email. Login still accepts older usernames.
    final normalized = normalizeEmail(email);
    if (normalized == null) {
      return jsonResponse(
        {'error': 'A valid email address is required', 'code': 'invalid_email'},
        statusCode: 400,
      );
    }
    if (password is! String || password.length < 8) {
      return badRequest('password is required (min 8 chars)');
    }
    final String? deviceId;
    final String? deviceName;
    try {
      deviceId = optString(body, 'deviceId');
      deviceName = optString(body, 'deviceName');
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    if (db.findUserByUsername(normalized) != null) {
      return jsonResponse(
          {'error': 'Email already registered', 'code': 'email_taken'},
          statusCode: 409);
    }

    if (verification != null) {
      // Apps released before verification would treat "code sent" as a finished
      // registration, so only send a code to an app that can ask for it.
      if (body['emailVerification'] != true) {
        return jsonResponse(
          {
            'error': 'Update the app to register',
            'code': 'verification_required'
          },
          statusCode: 403,
        );
      }
      try {
        return codeSent(await verification.start(
            normalized, () => hashPassword(password)));
      } on VerificationException catch (e) {
        return refusal(e);
      }
    }

    final user = AuthUserRecord(
      id: randomHex(16),
      username: normalized,
      salt: randomHex(
          16), // retained for legacy schema; Argon2 encodes its own salt
      passwordHash: hashPassword(password),
    );
    db.createUser(user);
    return jsonResponse(
        issueTokens(user, deviceId: deviceId, deviceName: deviceName),
        statusCode: 201);
  });

  if (verification != null) {
    router.post('/api/auth/register/verify', (Request request) async {
      final Map<String, dynamic> body;
      try {
        body = await readJsonBody(request) ?? <String, dynamic>{};
      } on FormatException {
        return badRequest('Request body must be a JSON object');
      }
      final id = body['verificationId'];
      final code = body['code'];
      if (id is! String || id.isEmpty) {
        return badRequest('verificationId is required');
      }
      if (code is! String || code.isEmpty) {
        return badRequest('code is required');
      }
      final String? deviceId;
      final String? deviceName;
      try {
        deviceId = optString(body, 'deviceId');
        deviceName = optString(body, 'deviceName');
      } on FormatException catch (e) {
        return badRequest(e.message);
      }
      try {
        final user = verification.confirm(id, code.trim());
        return jsonResponse(
            issueTokens(user, deviceId: deviceId, deviceName: deviceName),
            statusCode: 201);
      } on VerificationException catch (e) {
        return refusal(e);
      }
    });

    router.post('/api/auth/register/resend', (Request request) async {
      final Map<String, dynamic> body;
      try {
        body = await readJsonBody(request) ?? <String, dynamic>{};
      } on FormatException {
        return badRequest('Request body must be a JSON object');
      }
      final id = body['verificationId'];
      if (id is! String || id.isEmpty) {
        return badRequest('verificationId is required');
      }
      try {
        return codeSent(await verification.resend(id));
      } on VerificationException catch (e) {
        return refusal(e);
      }
    });
  }

  router.post('/api/auth/login', (Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    final username = identifier(body);
    final password = body['password'];
    if (username == null) return badRequest('email is required');
    if (password is! String || password.isEmpty) {
      return badRequest('password is required');
    }
    final String? deviceId;
    final String? deviceName;
    try {
      deviceId = optString(body, 'deviceId');
      deviceName = optString(body, 'deviceName');
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    final normalized = username.trim().toLowerCase();
    final record = db.findUserByUsername(normalized);
    if (record == null ||
        !verifyPassword(password, record.salt, record.passwordHash)) {
      return jsonResponse({'error': 'Invalid credentials'}, statusCode: 401);
    }
    if (record.isDisabled) {
      return jsonResponse(
        {'error': 'Account disabled', 'code': 'account_disabled'},
        statusCode: 403,
      );
    }

    // Transparent migration: rehash legacy pbkdf2/sha256 hashes to Argon2id.
    if (needsPasswordRehash(record.passwordHash)) {
      try {
        db.updateUserPasswordHash(record.id, hashPassword(password));
      } catch (_) {
        // Do not block login on rehash failure; next login can retry.
      }
    }

    return jsonResponse(
        issueTokens(record, deviceId: deviceId, deviceName: deviceName));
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
    final tokenRec = db.refreshTokenByHash(oldHash);
    if (tokenRec == null) {
      return jsonResponse({'error': 'Invalid or expired refresh token'},
          statusCode: 401);
    }
    // Reuse detection: a revoked token that was already replaced means the token
    // was replayed after rotation. Revoke the whole session as a safety measure.
    if (tokenRec.revokedAt != null) {
      if (tokenRec.replacedBy != null && tokenRec.sessionId != null) {
        db.revokeSessionById(tokenRec.sessionId!, userId: tokenRec.userId);
      }
      final revokedUser = db.findUserById(tokenRec.userId);
      if (revokedUser != null && revokedUser.isDisabled) {
        return jsonResponse(
          {'error': 'Account disabled', 'code': 'account_disabled'},
          statusCode: 403,
        );
      }
      return jsonResponse({'error': 'Invalid or expired refresh token'},
          statusCode: 401);
    }
    if (tokenRec.expiresAt.isBefore(DateTime.now().toUtc())) {
      final expiredUser = db.findUserById(tokenRec.userId);
      if (expiredUser != null && expiredUser.isDisabled) {
        return jsonResponse(
          {'error': 'Account disabled', 'code': 'account_disabled'},
          statusCode: 403,
        );
      }
      return jsonResponse({'error': 'Invalid or expired refresh token'},
          statusCode: 401);
    }
    final user = db.findUserById(tokenRec.userId);
    if (user == null) {
      return jsonResponse({'error': 'Invalid session'}, statusCode: 401);
    }
    if (user.isDisabled) {
      // Do not issue new tokens. Revoke the presented refresh token to limit reuse.
      db.revokeRefreshToken(oldHash);
      if (tokenRec.sessionId != null) {
        db.revokeSessionById(tokenRec.sessionId!, userId: user.id);
      }
      return jsonResponse(
        {'error': 'Account disabled', 'code': 'account_disabled'},
        statusCode: 403,
      );
    }
    final sessionId = tokenRec.sessionId ?? randomHex(16);
    final access = randomHex(32);
    final newRefresh = randomHex(32);
    final newRefreshHash = hashToken(newRefresh);
    // Rotate: revoke old refresh token and issue a new one.
    db.revokeRefreshToken(oldHash, replacedBy: newRefreshHash);
    db.createSession(
      sessionId: sessionId,
      tokenHash: hashToken(access),
      userId: user.id,
      deviceId: tokenRec.deviceId,
    );
    db.createRefreshToken(
      tokenHash: newRefreshHash,
      userId: user.id,
      sessionId: sessionId,
      deviceId: tokenRec.deviceId,
    );
    return jsonResponse({
      'ok': true,
      'session': {'id': sessionId},
      'token': access,
      'accessToken': access,
      'refreshToken': newRefresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
    });
  });

  router.post('/api/auth/logout', (Request request) async {
    final token = bearerToken(request);
    String? sessionId;
    String? userId;
    if (token != null) {
      final session = db.sessionForTokenHash(hashToken(token));
      if (session != null) {
        sessionId = session.id;
        userId = session.userId;
      }
      // Revoke the presented session (marks access token rows revoked and revokes
      // associated refresh tokens) to preserve an audit trail.
      if (sessionId != null && userId != null) {
        db.revokeSessionById(sessionId, userId: userId);
      } else {
        // Unknown/expired token: best-effort revoke by token hash row if present.
        db.deleteSessionByTokenHash(hashToken(token));
      }
    }
    Map<String, dynamic> body = <String, dynamic>{};
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on PayloadTooLargeException {
      rethrow;
    } catch (_) {
      body = <String, dynamic>{};
    }
    final refresh = body['refreshToken'];
    if (refresh is String && refresh.isNotEmpty) {
      final rec = db.refreshTokenByHash(hashToken(refresh));
      db.revokeRefreshToken(hashToken(refresh));
      // If we didn't have bearer context, revoke the refresh token's session too.
      if (sessionId == null && rec?.sessionId != null) {
        db.revokeSessionById(rec!.sessionId!, userId: rec.userId);
      }
    }
    return jsonResponse({'ok': true});
  });
}

/// Protected session management routes (mounted under /api/ with requireAuth).
void registerAuthSessionRoutes(Router router, AppDb db) {
  router.get('/auth/sessions', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final current = currentSessionId(request);
    final sessions = db.listSessionsForUser(userId);
    return jsonResponse({
      'items': sessions
          .map((s) => {
                'id': s.id,
                'deviceId': s.deviceId,
                'deviceName': s.deviceName,
                'createdAt': s.createdAt.toUtc().toIso8601String(),
                'expiresAt': s.expiresAt.toUtc().toIso8601String(),
                'lastSeenAt': s.lastSeenAt?.toUtc().toIso8601String(),
                'revokedAt': s.revokedAt?.toUtc().toIso8601String(),
                'isCurrent': s.id == current,
                'isActive': s.isActive,
              })
          .toList(),
    });
  });

  router.post('/auth/sessions/revoke-current', (Request request) async {
    final userId = currentUserId(request);
    final sessionId = currentSessionId(request);
    if (userId == null || sessionId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    db.revokeSessionById(sessionId, userId: userId);
    return jsonResponse({'ok': true, 'revokedSessionId': sessionId});
  });

  router.post('/auth/sessions/revoke-all', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    db.revokeAllSessionsForUser(userId);
    return jsonResponse({'ok': true});
  });

  router.post('/auth/sessions/<id>/revoke', (Request request, String id) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final session = db.findSessionById(id, userId: userId);
    if (session == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    db.revokeSessionById(id, userId: userId);
    return jsonResponse({'ok': true, 'revokedSessionId': id});
  });
}
