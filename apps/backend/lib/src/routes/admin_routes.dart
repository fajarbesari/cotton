import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../admin/admin_auth.dart';
import '../admin/passkey_service.dart';
import '../admin/totp.dart';
import '../auth.dart' show randomHex, hashToken;
import '../config.dart';
import '../db.dart';
import '../http.dart';
import '../metrics.dart';

/// Admin console routes (separate principal/sessions from end users).
///
/// Mounted only when ADMIN_CONSOLE_ENABLED. No endpoint returns end-user
/// ciphertext, key-bundle secrets, password hashes, or raw tokens.
void registerAdminRoutes(Router router, AppDb db, AppConfig config) {
  final startedAt = DateTime.now().toUtc();

  // Verified for unknown usernames, so they take as long as known ones.
  final unknownAdminHash = hashAdminPassword(randomHex(16));

  String requireReason(Map<String, dynamic> body) {
    final v = body['reason'];
    if (v == null) {
      throw const FormatException('reason is required');
    }
    if (v is! String) throw const FormatException('reason must be a string');
    final reason = v.trim();
    if (reason.isEmpty) {
      throw const FormatException('reason is required');
    }
    if (reason.length > 500) {
      throw const FormatException('reason is too long');
    }
    return reason;
  }

  Map<String, dynamic> safeAdminJson(AdminUserRecord admin) => {
        ...adminProfileJson(admin),
        'password_change_required': admin.mustChangePassword,
        'mfa_enrollment_required':
            config.adminMfaRequired && !admin.mfaEnabled,
      };

  /// Accepts the current TOTP code or an unused recovery code, once.
  Future<bool> consumeSecondFactor(AdminUserRecord admin, Object? code) async {
    if (code is! String || code.trim().isEmpty) return false;
    final secret = await db.decryptAdminMfaSecretForUser(
      admin.id,
      admin.mfaSecret,
      field: 'mfa_secret',
    );
    if (secret == null || secret.isEmpty) return false;
    final step = Totp.verifyStep(secret, code);
    return step != null
        ? db.tryMarkAdminTotpStepUsed(admin.id, step)
        : db.consumeAdminRecoveryCode(admin.id, hashAdminRecoveryCode(code));
  }

  /// Null when [code] proves the admin's enabled MFA, otherwise the refusal.
  Future<Response?> refuseWithoutSecondFactor(
      Request request, AdminUserRecord admin, Object? code,
      {required String action}) async {
    void audit(String outcome, String reason) => writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: action,
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: outcome,
          metadata: {'reason': reason},
        );
    if (admin.mfaLocked) {
      audit('denied', 'mfa_locked');
      return jsonResponse(
        {
          'error': 'MFA is temporarily locked. Try again later.',
          'code': 'mfa_locked',
        },
        statusCode: 429,
      );
    }
    if (await consumeSecondFactor(admin, code)) {
      db.clearAdminMfaFailures(admin.id);
      return null;
    }
    db.recordAdminMfaFailure(
      admin.id,
      maxAttempts: config.adminMfaMaxAttempts,
      lockDuration: Duration(minutes: config.adminMfaLockMinutes),
    );
    audit('failure', 'invalid_code');
    return jsonResponse(
      {
        'error': 'A current, unused authentication code is required',
        'code': 'invalid_credentials',
      },
      statusCode: 401,
    );
  }

  // POST /admin/v1/auth/login
  // MFA (TOTP) is required when enabled for the admin account.
  router.post('/auth/login', (Request request) async {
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
    final admin = db.findAdminUserByUsername(normalized);
    final passwordOk =
        verifyAdminPassword(password, admin?.passwordHash ?? unknownAdminHash);
    if (admin == null || admin.isDisabled || !passwordOk) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin?.id,
        actorRole: admin?.role,
        action: 'admin.login.failure',
        targetType: 'admin_user',
        targetId: admin?.id,
        outcome: 'failure',
        metadata: {'username': normalized},
      );
      incAdminMetric(request, 'admin_login_failures');
      return jsonResponse(
        {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
        statusCode: 401,
      );
    }

    // Verify TOTP (with replay guard) before issuing a session when MFA is enabled.
    // A valid unused recovery code is accepted as an alternative.
    if (admin.mfaEnabled) {
      if (admin.mfaLocked) {
        writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'username': normalized, 'mfa': true, 'locked': true},
        );
        incAdminMetric(request, 'admin_login_failures');
        return jsonResponse(
          {
            'error': 'MFA is temporarily locked. Try again later.',
            'code': 'mfa_locked',
          },
          statusCode: 429,
        );
      }
      final otp = body['otp'];
      if (otp == null || (otp is String && otp.trim().isEmpty)) {
        // The normal first step, so it is not a failed attempt. Logged because
        // it also shows that somebody knows the password.
        writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.login.code_required',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'success',
        );
        return jsonResponse(
          {
            'error': 'Enter your authenticator or recovery code',
            'code': 'mfa_code_required',
          },
          statusCode: 401,
        );
      }
      var mfaOk = false;
      var mfaMethod = 'totp';
      if (otp is String) {
        final mfaSecret = await db.decryptAdminMfaSecretForUser(
          admin.id,
          admin.mfaSecret,
          field: 'mfa_secret',
        );
        if (mfaSecret != null && mfaSecret.isNotEmpty) {
          final step = Totp.verifyStep(mfaSecret, otp);
          if (step != null) {
            // Replay guard: reject reused step (including within window).
            mfaOk = db.tryMarkAdminTotpStepUsed(admin.id, step);
            if (!mfaOk) {
              mfaMethod = 'totp_replay';
            }
          } else {
            // Try recovery code alternative (consumed on success).
            final codeHash = hashAdminRecoveryCode(otp);
            mfaOk = db.consumeAdminRecoveryCode(admin.id, codeHash);
            mfaMethod = 'recovery_code';
          }
        } else {
          // Secret is encrypted but cannot be decrypted (missing/wrong key).
          // Fail safe: do not allow TOTP verification.
          mfaMethod = 'totp_unavailable';
        }
      }
      if (!mfaOk) {
        db.recordAdminMfaFailure(
          admin.id,
          maxAttempts: config.adminMfaMaxAttempts,
          lockDuration: Duration(minutes: config.adminMfaLockMinutes),
        );
        writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'username': normalized, 'mfa': true, 'method': mfaMethod},
        );
        incAdminMetric(request, 'admin_login_failures');
        return jsonResponse(
          {
            // Happens when signing in right after enrolling with the same code.
            'error': mfaMethod == 'totp_replay'
                ? 'This code was already used, wait for the next one'
                : 'Invalid credentials',
            'code': 'invalid_credentials',
          },
          statusCode: 401,
        );
      }
      db.clearAdminMfaFailures(admin.id);
    }

    if (needsAdminPasswordRehash(admin.passwordHash)) {
      try {
        // Rehash is safe here because password was just verified.
        db.db.execute('UPDATE admin_users SET password_hash = ? WHERE id = ?',
            [hashAdminPassword(password), admin.id]);
      } catch (_) {
        // Do not block login.
      }
    }

    final sessionId = randomHex(16);
    final accessToken = randomHex(32);
    db.createAdminSession(
      sessionId: sessionId,
      tokenHash: hashToken(accessToken),
      adminUserId: admin.id,
      ttl: Duration(seconds: config.adminAccessTokenTtlSeconds),
    );
    db.updateAdminLastLogin(admin.id);

    writeAdminAuditLog(
      db,
      request,
      actorAdminId: admin.id,
      actorRole: admin.role,
      action: 'admin.login.success',
      targetType: 'admin_user',
      targetId: admin.id,
      outcome: 'success',
      metadata: {'sessionId': sessionId, 'mfa': admin.mfaEnabled},
    );
    incAdminMetric(request, 'admin_login_success');

    final fresh = db.findAdminUserById(admin.id) ?? admin;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      'accessToken': accessToken,
      'tokenType': 'Bearer',
      'expiresInSeconds': config.adminAccessTokenTtlSeconds,
      'mfa_required': fresh.mfaEnabled,
      // No refresh token in MVP (short-lived session + re-login). TODO: add admin refresh tokens.
    });
  });

  // POST /admin/v1/auth/logout
  router.post('/auth/logout', (Request request) async {
    final token = adminBearerToken(request);
    if (token != null) {
      final session = db.adminSessionForTokenHash(hashToken(token));
      if (session != null) {
        db.revokeAdminSessionByTokenHash(hashToken(token));
        final admin = db.findAdminUserById(session.adminUserId);
        writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin?.id,
          actorRole: admin?.role,
          action: 'admin.logout',
          targetType: 'admin_session',
          targetId: session.id,
          outcome: 'success',
        );
      } else {
        db.revokeAdminSessionByTokenHash(hashToken(token));
      }
    }
    return jsonResponse({'ok': true});
  });

  final passkeyService = AdminPasskeyService(db);

  List<String> decodeStringList(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) return const [];
      return decoded.whereType<String>().toList();
    } catch (_) {
      return const [];
    }
  }

  Uint8List b64urlDecodeForRoute(String input) {
    final normalized = base64Url.normalize(input.trim());
    return Uint8List.fromList(base64Url.decode(normalized));
  }

  Map<String, dynamic> passkeyCredentialJson(AdminWebAuthnCredentialRecord c) {
    return {
      'id': c.id,
      'name': c.name,
      'createdAt': c.createdAt.toUtc().toIso8601String(),
      'lastUsedAt': c.lastUsedAt?.toUtc().toIso8601String(),
      'revokedAt': c.revokedAt?.toUtc().toIso8601String(),
      'transports': decodeStringList(c.transportsJson),
      'aaguid': c.aaguid,
      'signCount': c.signCount,
    };
  }

  Response passkeysDisabled() => jsonResponse(
        {'error': 'Passkeys are not enabled', 'code': 'passkeys_disabled'},
        statusCode: 404,
      );

  Response passkeyConfigError(String message) => jsonResponse(
        {'error': message, 'code': 'passkey_config_error'},
        statusCode: 503,
      );

  // POST /admin/v1/auth/passkey/login/options
  // Default: verifies password (step-up after password) and returns passkey assertion options.
  // Minimal passwordless mode (feature-flagged): when mode=="passwordless" and
  // ADMIN_PASSKEY_PASSWORDLESS_ENABLED=true, accepts username without password and
  // issues options only if the admin has an active passkey. Generic failures avoid
  // obvious account enumeration; limitations are documented in code/spec (no
  // discoverable/usernameless flow, username still required).
  router.post('/auth/passkey/login/options', (Request request) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    if (config.adminPasskeyRpId.isEmpty || config.adminPasskeyOrigins.isEmpty) {
      return passkeyConfigError('Passkey RP/origin is not configured');
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final username = body['username'];
    final password = body['password'];
    final mode = body['mode'];
    final wantsPasswordless = mode == 'passwordless';
    if (username is! String || username.trim().isEmpty) {
      return badRequest('username is required');
    }
    if (wantsPasswordless && !config.adminPasskeyPasswordlessEnabled) {
      return jsonResponse(
        {
          'error': 'Passwordless passkey login is not enabled',
          'code': 'passkey_passwordless_disabled',
        },
        statusCode: 400,
      );
    }
    if (!wantsPasswordless) {
      if (password is! String || password.isEmpty) {
        return badRequest('password is required');
      }
    } else {
      // Passwordless mode: password must not be required/provided as the factor.
      if (password is String && password.isNotEmpty) {
        return badRequest('password must not be provided in passwordless mode');
      }
    }

    final normalized = username.trim().toLowerCase();
    final admin = db.findAdminUserByUsername(normalized);
    // Always checked, so an unknown or disabled account takes as long.
    final passwordOk = wantsPasswordless ||
        verifyAdminPassword(
            password as String, admin?.passwordHash ?? unknownAdminHash);
    if (admin == null || admin.isDisabled) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin?.id,
        actorRole: admin?.role,
        action: 'admin.passkey.login_options.failure',
        targetType: 'admin_user',
        targetId: admin?.id,
        outcome: 'failure',
        metadata: {'username': normalized, 'mode': wantsPasswordless ? 'passwordless' : 'password_stepup'},
      );
      incAdminMetric(request, 'admin_login_failures');
      return jsonResponse(
        {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
        statusCode: 401,
      );
    }

    if (!wantsPasswordless) {
      if (!passwordOk) {
        writeAdminAuditLog(
          db,
          request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login_options.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'username': normalized, 'mode': 'password_stepup'},
        );
        incAdminMetric(request, 'admin_login_failures');
        return jsonResponse(
          {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
          statusCode: 401,
        );
      }
    }

    final credentials = db.listAdminWebAuthnCredentials(admin.id);
    if (credentials.isEmpty) {
      return jsonResponse(
        {'error': 'No passkey registered', 'code': 'passkey_not_registered'},
        statusCode: 400,
      );
    }

    final pendingId = randomHex(16);
    final expiresAt = DateTime.now().toUtc().add(
          Duration(seconds: config.adminPasskeyChallengeTtlSeconds),
        );
    db.createAdminPendingLogin(
      id: pendingId,
      adminUserId: admin.id,
      expiresAt: expiresAt,
    );

    final challenge = passkeyService.generateChallengeB64Url();
    final challengeId = randomHex(16);
    db.insertAdminWebAuthnChallenge(
      id: challengeId,
      adminUserId: admin.id,
      sessionPurpose: 'authentication',
      challengeHash: passkeyService.hashChallenge(challenge),
      rpId: config.adminPasskeyRpId,
      origin: config.adminPasskeyOrigins.first,
      userVerification: 'required',
      expiresAt: expiresAt,
      metadataJson: jsonEncode({'pendingLoginId': pendingId}),
    );
    db.setAdminPendingLoginChallengeHash(
        pendingId, passkeyService.hashChallenge(challenge));

    final options = passkeyService.buildAuthenticationOptions(
      challengeB64Url: challenge,
      rpId: config.adminPasskeyRpId,
      credentials: credentials,
    );

    return jsonResponse({
      'ok': true,
      'pendingLoginId': pendingId,
      'challengeId': challengeId,
      'options': options,
    });
  });

  // POST /admin/v1/auth/passkey/login/verify
  router.post('/auth/passkey/login/verify', (Request request) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    if (config.adminPasskeyRpId.isEmpty || config.adminPasskeyOrigins.isEmpty) {
      return passkeyConfigError('Passkey RP/origin is not configured');
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final pendingLoginId = body['pendingLoginId'];
    final challengeId = body['challengeId'];
    final credential = body['credential'];
    if (pendingLoginId is! String || pendingLoginId.isEmpty) {
      return badRequest('pendingLoginId is required');
    }
    if (challengeId is! String || challengeId.isEmpty) {
      return badRequest('challengeId is required');
    }
    if (credential is! Map) {
      return badRequest('credential is required');
    }

    final pending = db.getAdminPendingLogin(pendingLoginId);
    if (pending == null ||
        pending.usedAt != null ||
        pending.expiresAt.isBefore(DateTime.now().toUtc())) {
      return jsonResponse(
          {'error': 'Invalid or expired login challenge', 'code': 'invalid_challenge'},
          statusCode: 401);
    }

    final admin = db.findAdminUserById(pending.adminUserId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse(
          {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
          statusCode: 401);
    }

    final challenge = db.getAdminWebAuthnChallenge(challengeId);
    if (challenge == null ||
        challenge.usedAt != null ||
        challenge.expiresAt.isBefore(DateTime.now().toUtc()) ||
        challenge.sessionPurpose != 'authentication' ||
        challenge.adminUserId != admin.id) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'invalid_challenge'});
      return jsonResponse(
          {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
          statusCode: 401);
    }

    // Bind pending login to challenge hash.
    if (pending.challengeHash == null ||
        pending.challengeHash != challenge.challengeHash) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'challenge_binding_mismatch'});
      return jsonResponse(
          {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
          statusCode: 401);
    }

    // Reconstruct challenge value is not stored (hash only). We must instead
    // verify by trying to find credential and verifying signature against the
    // expected challenge. Since we store only hash, the client must echo the
    // challenge by using the WebAuthn response (clientDataJSON contains it).
    // We verify by hashing clientDataJSON.challenge and comparing to stored hash.
    final response = credential['response'];
    if (response is! Map) {
      return badRequest('credential.response is required');
    }
    final clientDataJsonB64 = response['clientDataJSON'];
    if (clientDataJsonB64 is! String) {
      return badRequest('clientDataJSON is required');
    }
    String challengeValue;
    try {
      final decoded = jsonDecode(utf8.decode(b64urlDecodeForRoute(clientDataJsonB64)));
      challengeValue = (decoded as Map)['challenge'] as String;
    } catch (_) {
      return badRequest('Invalid clientDataJSON');
    }
    if (passkeyService.hashChallenge(challengeValue) != challenge.challengeHash) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'challenge_mismatch'});
      return jsonResponse(
          {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
          statusCode: 401);
    }

    final rawId = credential['rawId'] ?? credential['id'];
    if (rawId is! String || rawId.isEmpty) {
      return badRequest('credential.rawId is required');
    }
    final storedCred = db.getAdminWebAuthnCredentialByCredentialId(rawId);
    if (storedCred == null ||
        storedCred.adminUserId != admin.id ||
        storedCred.isRevoked) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'credential_not_found'});
      incAdminMetric(request, 'admin_login_failures');
      return jsonResponse(
          {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
          statusCode: 401);
    }

    try {
      final verified = await passkeyService.verifyAuthentication(
        credential: Map<String, dynamic>.from(credential),
        expectedChallengeB64Url: challengeValue,
        expectedRpId: config.adminPasskeyRpId,
        allowedOrigins: config.adminPasskeyOrigins.toSet(),
        storedCredential: storedCred,
      );

      if (!db.consumeAdminWebAuthnChallenge(challengeId,
          adminUserId: admin.id, purpose: 'authentication')) {
        return jsonResponse(
            {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
            statusCode: 401);
      }
      if (!db.consumeAdminPendingLogin(pendingLoginId, adminUserId: admin.id)) {
        return jsonResponse(
            {'error': 'Invalid or expired login challenge', 'code': 'invalid_challenge'},
            statusCode: 401);
      }

      db.updateAdminWebAuthnCredentialUse(storedCred.id,
          signCount: verified.newSignCount);

      final sessionId = randomHex(16);
      final accessToken = randomHex(32);
      db.createAdminSession(
        sessionId: sessionId,
        tokenHash: hashToken(accessToken),
        adminUserId: admin.id,
        ttl: Duration(seconds: config.adminAccessTokenTtlSeconds),
      );
      db.updateAdminLastLogin(admin.id);
      db.clearAdminMfaFailures(admin.id);

      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.success',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'success',
          metadata: {
            'sessionId': sessionId,
            'credentialId': storedCred.id,
            'mfa': true,
            'method': 'passkey',
          });
      incAdminMetric(request, 'admin_login_success');

      final fresh = db.findAdminUserById(admin.id) ?? admin;
      return jsonResponse({
        'ok': true,
        'admin': safeAdminJson(fresh),
        'accessToken': accessToken,
        'tokenType': 'Bearer',
        'expiresInSeconds': config.adminAccessTokenTtlSeconds,
        'mfa_required': fresh.mfaEnabled,
        'mfa_method': 'passkey',
      });
    } catch (e) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: 'admin.passkey.login.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'verification_failed'});
      incAdminMetric(request, 'admin_login_failures');
      return jsonResponse(
          {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
          statusCode: 401);
    }
  });

  // Authenticated admin routes (RBAC enforced per-handler).
  final authed = Router();

  authed.get('/me', (Request request) async {
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    return jsonResponse({
      'admin': safeAdminJson(admin),
      'permissions': [...?AdminPermissions.rolePermissions[admin.role]],
      'password_change_required': admin.mustChangePassword,
      'mfa_enrollment_required': config.adminMfaRequired && !admin.mfaEnabled,
    });
  });

  // POST /admin/v1/me/password {current_password, new_password, otp?}
  // Keeps this session and revokes the admin's other ones.
  authed.post('/me/password', (Request request) async {
    final adminId = currentAdminId(request);
    final admin = adminId == null ? null : db.findAdminUserById(adminId);
    if (admin == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final current = body['current_password'];
    final next = body['new_password'];
    if (current is! String || current.isEmpty) {
      return badRequest('current_password is required');
    }
    if (next is! String || next.isEmpty) {
      return badRequest('new_password is required');
    }

    const action = 'admin.password.change';
    if (!verifyAdminPassword(current, admin.passwordHash)) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: admin.role,
          action: action,
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'invalid_password'});
      return jsonResponse(
        {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
        statusCode: 401,
      );
    }
    // Checked before the second factor, which can be used only once.
    if (next.length < minAdminPasswordLength) {
      return jsonResponse(
        {
          'error':
              'The new password must be at least $minAdminPasswordLength characters',
          'code': 'weak_password',
        },
        statusCode: 400,
      );
    }
    if (next == current) {
      return jsonResponse(
        {
          'error': 'The new password must differ from the current one',
          'code': 'password_unchanged',
        },
        statusCode: 400,
      );
    }
    if (admin.mfaEnabled) {
      final refusal = await refuseWithoutSecondFactor(
          request, admin, body['otp'],
          action: action);
      if (refusal != null) return refusal;
    }

    db.updateAdminUserPasswordHash(admin.id, hashAdminPassword(next),
        mustChangePassword: false);
    final revoked = db.revokeAdminSessionsExcept(admin.id,
        keepSessionId: currentAdminSessionId(request));
    db.clearAdminPendingLoginsForUser(admin.id);
    db.clearAdminWebAuthnChallengesForUser(admin.id);
    writeAdminAuditLog(db, request,
        actorAdminId: admin.id,
        actorRole: admin.role,
        action: action,
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'success',
        metadata: {'sessionsRevoked': revoked});
    return jsonResponse({'ok': true, 'revoked_sessions': revoked});
  });

  authed.get('/me/sessions', (Request request) async {
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    // Any authenticated admin may view own sessions (metadata only).
    final items = db.listAdminSessionsForAdminUser(adminId);
    final currentSessionId = currentAdminSessionId(request);
    final mapped = items
        .map((s) => {
              ...s,
              'isCurrent': s['id'] == currentSessionId,
            })
        .toList();
    return jsonResponse({'items': mapped});
  });

  authed.post('/me/sessions/revoke', (Request request) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request) ?? '';
    final currentSessionId = currentAdminSessionId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final sessionId = body['sessionId'];
    final allExceptCurrent = body['all_except_current'] == true || body['allExceptCurrent'] == true;
    if (sessionId != null && sessionId is! String) {
      return badRequest('sessionId must be a string');
    }

    if (allExceptCurrent) {
      db.revokeAdminSessionsExcept(adminId, keepSessionId: currentSessionId);
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: adminRole,
          action: 'admin.session.revoke',
          targetType: 'admin_user',
          targetId: adminId,
          reason: reason,
          outcome: 'success',
          metadata: {'scope': 'all_except_current'});
      return jsonResponse({'ok': true, 'scope': 'all_except_current'});
    }

    if (sessionId is String && sessionId.isNotEmpty) {
      final ok = db.revokeAdminSessionById(sessionId, adminUserId: adminId);
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: adminRole,
          action: 'admin.session.revoke',
          targetType: 'admin_session',
          targetId: sessionId,
          reason: reason,
          outcome: ok ? 'success' : 'not_found',
          metadata: {'self': true});
      if (!ok) {
        return jsonResponse({'error': 'Not found'}, statusCode: 404);
      }
      return jsonResponse({'ok': true, 'sessionId': sessionId});
    }

    // Default: revoke all own sessions including current? No, be explicit; revoke all except current is safer default? 
    // Prompt: "POST /admin/v1/me/sessions/revoke {reason, sessionId? or all_except_current}"
    // If neither specified, revoke all (including current) as explicit action.
    db.revokeAllAdminSessionsForUser(adminId);
    writeAdminAuditLog(db, request,
        actorAdminId: adminId,
        actorRole: adminRole,
        action: 'admin.session.revoke',
        targetType: 'admin_user',
        targetId: adminId,
        reason: reason,
        outcome: 'success',
        metadata: {'scope': 'all'});
    return jsonResponse({'ok': true, 'scope': 'all'});
  });

  // POST /admin/v1/auth/mfa/enroll (authed admin) {code?}
  // Generates a pending TOTP secret and returns it ONCE. Does not enable MFA.
  // Replacing an enabled authenticator needs a code from it (or a recovery
  // code); a session alone must not be enough to take over the second factor.
  authed.post('/auth/mfa/enroll', (Request request) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }

    if (admin.mfaEnabled) {
      final Map<String, dynamic> body;
      try {
        body = await readJsonBody(request) ?? <String, dynamic>{};
      } on FormatException {
        return badRequest('Request body must be a JSON object');
      }
      final refusal = await refuseWithoutSecondFactor(
          request, admin, body['code'],
          action: 'admin.mfa.enroll');
      if (refusal != null) return refusal;
    }

    final secretBase32 = Totp.generateSecret();
    await db.setAdminMfaPendingSecret(admin.id, secretBase32);

    writeAdminAuditLog(
      db,
      request,
      actorAdminId: admin.id,
      actorRole: adminRole,
      action: 'admin.mfa.enroll',
      targetType: 'admin_user',
      targetId: admin.id,
      outcome: 'success',
      metadata: {'pending': true},
    );

    // One-time response only; never log or persist in audit.
    final issuer = config.adminMfaIssuer;
    final account = admin.username;
    return jsonResponse({
      'ok': true,
      'issuer': issuer,
      'account': account,
      'secret_base32': secretBase32,
      'otpauth_uri': Totp.otpauthUri(
        secretBase32: secretBase32,
        account: account,
        issuer: issuer,
      ),
    });
  });

  // POST /admin/v1/auth/mfa/confirm (authed admin) {code, revoke_all_sessions?}
  // Verifies pending secret and enables MFA.
  // On success: enables MFA, stores recovery code hashes, revokes admin sessions
  // (default: keep current, revoke others; revoke_all_sessions=true revokes all),
  // and returns recovery codes ONE TIME.
  authed.post('/auth/mfa/confirm', (Request request) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    final sessionId = currentAdminSessionId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (admin.mfaPendingSecret == null) {
      return badRequest('No pending MFA enrollment');
    }
    if (admin.mfaLocked) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.confirm',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'denied',
        metadata: {'reason': 'mfa_locked'},
      );
      return jsonResponse(
        {
          'error': 'MFA is temporarily locked. Try again later.',
          'code': 'mfa_locked',
        },
        statusCode: 429,
      );
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final code = body['code'];
    if (code is! String || code.trim().isEmpty) {
      return badRequest('code is required');
    }
    final revokeAllSessions = body['revoke_all_sessions'] == true;
    final pendingSecret = await db.decryptAdminMfaSecretForUser(
      admin.id,
      admin.mfaPendingSecret,
      field: 'mfa_pending_secret',
    );
    if (pendingSecret == null || pendingSecret.isEmpty) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      return jsonResponse(
        {'error': 'Invalid code', 'code': 'invalid_code'},
        statusCode: 400,
      );
    }
    final step = Totp.verifyStep(pendingSecret, code);
    if (step == null) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.confirm',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'failure',
        metadata: {'reason': 'invalid_code'},
      );
      return jsonResponse(
        {'error': 'Invalid code', 'code': 'invalid_code'},
        statusCode: 400,
      );
    }
    // Replay guard (pending secret should be fresh, but enforce anyway).
    if (!db.tryMarkAdminTotpStepUsed(admin.id, step)) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.confirm',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'failure',
        metadata: {'reason': 'replayed_code'},
      );
      return jsonResponse(
        {
          'error':
              'This code was already used. Wait for the next code and try again.',
          'code': 'mfa_code_replayed',
        },
        statusCode: 400,
      );
    }

    db.confirmAdminMfa(admin.id);
    db.clearAdminMfaFailures(admin.id);

    // Generate recovery codes (shown ONCE). Store only hashes.
    final recoveryCodes = generateAdminRecoveryCodes(count: 8);
    db.replaceAdminRecoveryCodes(
      admin.id,
      recoveryCodes.map(hashAdminRecoveryCode).toList(),
    );

    // Revoke sessions to prevent stale sessions surviving MFA change.
    // Default: keep current session. revoke_all_sessions=true revokes all.
    if (revokeAllSessions) {
      db.revokeAllAdminSessionsForUser(admin.id);
    } else {
      db.revokeAdminSessionsExcept(admin.id, keepSessionId: sessionId);
    }

    writeAdminAuditLog(
      db,
      request,
      actorAdminId: admin.id,
      actorRole: adminRole,
      action: 'admin.mfa.confirm',
      targetType: 'admin_user',
      targetId: admin.id,
      outcome: 'success',
      metadata: {
        'recovery_codes_generated': recoveryCodes.length,
        'other_sessions_revoked': true,
        'revoke_all_sessions': revokeAllSessions,
      },
    );

    final fresh = db.findAdminUserById(admin.id) ?? admin;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      // ONE-TIME ONLY: plaintext recovery codes. Never logged or stored.
      'recovery_codes': recoveryCodes,
      'recovery_codes_note':
          'Store these recovery codes securely. They are shown only once and can each be used one time if you lose access to your authenticator.',
      'sessions_note': revokeAllSessions
          ? 'All admin sessions were revoked, including this session. Sign in again.'
          : 'Other admin sessions were revoked. This session remains active.',
      'revoke_all_sessions': revokeAllSessions,
    });
  });

  // POST /admin/v1/auth/mfa/disable (authed admin) {code, reason, revoke_all_sessions?}
  // Requires valid current TOTP code (or recovery code) + reason.
  // Policy: when ADMIN_MFA_REQUIRED is true, disabling is rejected (403).
  // On success: disables MFA, removes recovery codes, revokes admin sessions
  // (default: keep current, revoke others; revoke_all_sessions=true revokes all).
  authed.post('/auth/mfa/disable', (Request request) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    final sessionId = currentAdminSessionId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!admin.mfaEnabled) {
      return badRequest('MFA is not enabled');
    }
    if (admin.mfaLocked) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.disable',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'denied',
        metadata: {'reason': 'mfa_locked'},
      );
      return jsonResponse(
        {
          'error': 'MFA is temporarily locked. Try again later.',
          'code': 'mfa_locked',
        },
        statusCode: 429,
      );
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    if (config.adminMfaRequired) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.disable',
        targetType: 'admin_user',
        targetId: admin.id,
        reason: reason,
        outcome: 'denied',
        metadata: {'reason': 'mfa_required_by_policy'},
      );
      return jsonResponse(
        {
          'error': 'MFA is required by policy and cannot be disabled',
          'code': 'mfa_required_by_policy',
        },
        statusCode: 403,
      );
    }

    final code = body['code'];
    if (code is! String || code.trim().isEmpty) {
      return badRequest('code is required');
    }
    final revokeAllSessions = body['revoke_all_sessions'] == true;
    var mfaOk = false;
    var mfaMethod = 'totp';
    final mfaSecret = await db.decryptAdminMfaSecretForUser(
      admin.id,
      admin.mfaSecret,
      field: 'mfa_secret',
    );
    if (mfaSecret != null && mfaSecret.isNotEmpty) {
      final step = Totp.verifyStep(mfaSecret, code);
      if (step != null) {
        mfaOk = db.tryMarkAdminTotpStepUsed(admin.id, step);
        if (!mfaOk) mfaMethod = 'totp_replay';
      } else {
        final codeHash = hashAdminRecoveryCode(code);
        mfaOk = db.consumeAdminRecoveryCode(admin.id, codeHash);
        mfaMethod = 'recovery_code';
      }
    } else {
      // Secret undecryptable (missing/wrong key). Fail safe.
      mfaMethod = 'totp_unavailable';
    }
    if (!mfaOk) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      final replayed = mfaMethod == 'totp_replay';
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.disable',
        targetType: 'admin_user',
        targetId: admin.id,
        reason: reason,
        outcome: 'failure',
        metadata: {
          'reason': replayed ? 'replayed_code' : 'invalid_code',
          'method': mfaMethod,
        },
      );
      return jsonResponse(
        {
          'error': replayed
              ? 'This code was already used. Wait for the next code and try again.'
              : 'Invalid code',
          'code': replayed ? 'mfa_code_replayed' : 'invalid_code',
        },
        statusCode: 400,
      );
    }

    db.disableAdminMfa(admin.id);
    db.clearAdminMfaFailures(admin.id);
    // Revoke sessions to prevent stale sessions surviving MFA change.
    // Default: keep current session. revoke_all_sessions=true revokes all.
    if (revokeAllSessions) {
      db.revokeAllAdminSessionsForUser(admin.id);
    } else {
      db.revokeAdminSessionsExcept(admin.id, keepSessionId: sessionId);
    }

    writeAdminAuditLog(
      db,
      request,
      actorAdminId: admin.id,
      actorRole: adminRole,
      action: 'admin.mfa.disable',
      targetType: 'admin_user',
      targetId: admin.id,
      reason: reason,
      outcome: 'success',
      metadata: {
        'other_sessions_revoked': true,
        'method': mfaMethod,
        'revoke_all_sessions': revokeAllSessions,
      },
    );

    final fresh = db.findAdminUserById(admin.id) ?? admin;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      'sessions_note': revokeAllSessions
          ? 'All admin sessions were revoked, including this session. Sign in again.'
          : 'Other admin sessions were revoked. This session remains active.',
      'revoke_all_sessions': revokeAllSessions,
    });
  });

  // GET /admin/v1/auth/mfa/recovery-codes (authed, MFA-enabled admin)
  // Returns only the remaining unused recovery code count (no codes).
  authed.get('/auth/mfa/recovery-codes', (Request request) async {
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!admin.mfaEnabled) {
      return badRequest('MFA is not enabled');
    }
    final remaining = db.countUnusedAdminRecoveryCodes(admin.id);
    return jsonResponse({
      'ok': true,
      'remaining': remaining,
      // Not every role may read /config.
      'required': config.adminMfaRequired,
    });
  });

  // POST /admin/v1/auth/mfa/recovery-codes/regenerate (authed)
  // Body: {code, reason, revoke_all_sessions?}
  // Requires valid current TOTP code (or recovery code) + reason.
  // Generates a new set, replaces stored hashes, revokes sessions, returns new
  // codes ONE TIME only.
  authed.post('/auth/mfa/recovery-codes/regenerate', (Request request) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    final sessionId = currentAdminSessionId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!admin.mfaEnabled) {
      return badRequest('MFA is not enabled');
    }
    if (admin.mfaLocked) {
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.recovery_codes.regenerate',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'denied',
        metadata: {'reason': 'mfa_locked'},
      );
      return jsonResponse(
        {
          'error': 'MFA is temporarily locked. Try again later.',
          'code': 'mfa_locked',
        },
        statusCode: 429,
      );
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final code = body['code'];
    if (code is! String || code.trim().isEmpty) {
      return badRequest('code is required');
    }
    final revokeAllSessions = body['revoke_all_sessions'] == true;

    var mfaOk = false;
    var mfaMethod = 'totp';
    final mfaSecret = await db.decryptAdminMfaSecretForUser(
      admin.id,
      admin.mfaSecret,
      field: 'mfa_secret',
    );
    if (mfaSecret != null && mfaSecret.isNotEmpty) {
      final step = Totp.verifyStep(mfaSecret, code);
      if (step != null) {
        mfaOk = db.tryMarkAdminTotpStepUsed(admin.id, step);
        if (!mfaOk) mfaMethod = 'totp_replay';
      } else {
        final codeHash = hashAdminRecoveryCode(code);
        mfaOk = db.consumeAdminRecoveryCode(admin.id, codeHash);
        mfaMethod = 'recovery_code';
      }
    } else {
      // Secret undecryptable (missing/wrong key). Fail safe.
      mfaMethod = 'totp_unavailable';
    }
    if (!mfaOk) {
      db.recordAdminMfaFailure(
        admin.id,
        maxAttempts: config.adminMfaMaxAttempts,
        lockDuration: Duration(minutes: config.adminMfaLockMinutes),
      );
      final replayed = mfaMethod == 'totp_replay';
      writeAdminAuditLog(
        db,
        request,
        actorAdminId: admin.id,
        actorRole: adminRole,
        action: 'admin.mfa.recovery_codes.regenerate',
        targetType: 'admin_user',
        targetId: admin.id,
        reason: reason,
        outcome: 'failure',
        metadata: {
          'reason': replayed ? 'replayed_code' : 'invalid_code',
          'method': mfaMethod,
        },
      );
      return jsonResponse(
        {
          'error': replayed
              ? 'This code was already used. Wait for the next code and try again.'
              : 'Invalid code',
          'code': replayed ? 'mfa_code_replayed' : 'invalid_code',
        },
        statusCode: 400,
      );
    }

    final recoveryCodes = generateAdminRecoveryCodes(count: 8);
    db.replaceAdminRecoveryCodes(
      admin.id,
      recoveryCodes.map(hashAdminRecoveryCode).toList(),
    );
    db.clearAdminMfaFailures(admin.id);

    if (revokeAllSessions) {
      db.revokeAllAdminSessionsForUser(admin.id);
    } else {
      db.revokeAdminSessionsExcept(admin.id, keepSessionId: sessionId);
    }

    writeAdminAuditLog(
      db,
      request,
      actorAdminId: admin.id,
      actorRole: adminRole,
      action: 'admin.mfa.recovery_codes.regenerate',
      targetType: 'admin_user',
      targetId: admin.id,
      reason: reason,
      outcome: 'success',
      metadata: {
        'recovery_codes_generated': recoveryCodes.length,
        'other_sessions_revoked': true,
        'method': mfaMethod,
        'revoke_all_sessions': revokeAllSessions,
      },
    );

    return jsonResponse({
      'ok': true,
      // ONE-TIME ONLY: plaintext recovery codes. Never logged or stored.
      'recovery_codes': recoveryCodes,
      'recovery_codes_note':
          'Store these recovery codes securely. They are shown only once and can each be used one time if you lose access to your authenticator.',
      'sessions_note': revokeAllSessions
          ? 'All admin sessions were revoked, including this session. Sign in again.'
          : 'Other admin sessions were revoked. This session remains active.',
      'revoke_all_sessions': revokeAllSessions,
    });
  });

  authed.get('/users', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.usersRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final qp = request.url.queryParameters;
    final query = qp['query']?.trim();
    final limit = int.tryParse(qp['limit'] ?? '50') ?? 50;
    final offset = int.tryParse(qp['offset'] ?? '0') ?? 0;
    if (limit < 1 || limit > 200) return badRequest('limit must be 1..200');
    if (offset < 0) return badRequest('offset must be >= 0');
    if (query != null && query.length > 128) {
      return badRequest('query is too long');
    }
    final status = qp['status'] ?? 'all';
    if (!const {'all', 'active', 'disabled'}.contains(status)) {
      return badRequest('status must be all, active or disabled');
    }
    final disabled = status == 'all' ? null : status == 'disabled';
    final items = db.listUsersForAdmin(
        query: query, disabled: disabled, limit: limit, offset: offset);
    incAdminMetric(request, 'admin_user_lookup');
    return jsonResponse({
      'items': items,
      'total': db.countUsersForAdmin(query: query, disabled: disabled),
      'limit': limit,
      'offset': offset,
    });
  });

  authed.get('/users/<id>', (Request request, String id) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.usersRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final user = db.getUserForAdmin(id);
    if (user == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    final sessionsAllowed =
        AdminPermissions.allows(role, AdminPermissions.usersSessionsRead);
    final sessions = sessionsAllowed ? db.listUserSessionsForAdmin(id) : <Map<String, dynamic>>[];
    incAdminMetric(request, 'admin_user_detail');
    return jsonResponse({
      'user': user,
      'sessions': sessions,
      // Explicitly metadata-only. No ciphertext/key/token/hash fields.
    });
  });

  Future<Response> mutationUserAction(
    Request request,
    String id, {
    required String permission,
    required String action,
    required Future<Response> Function(String reason, Map<String, dynamic> user)
        handler,
  }) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request) ?? '';
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(adminRole, permission)) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: adminRole,
          action: 'admin.authz.denied',
          targetType: 'user',
          targetId: id,
          outcome: 'denied',
          metadata: {'permission': permission, 'action': action});
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    final user = db.getUserForAdmin(id);
    if (user == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }

    try {
      final response = await handler(reason, user);
      // Handler is responsible for audit on success/failure details.
      return response;
    } catch (e) {
      try {
        writeAdminAuditLog(db, request,
            actorAdminId: adminId,
            actorRole: adminRole,
            action: action,
            targetType: 'user',
            targetId: id,
            reason: reason,
            outcome: 'failure',
            metadata: {'errorType': e.runtimeType.toString()});
      } catch (_) {
        stderr.writeln(
            'admin_audit_log_write_failed action=$action target=$id');
      }
      return jsonResponse({'error': 'Internal server error'}, statusCode: 500);
    }
  }

  authed.post('/users/<id>/disable', (Request request, String id) async {
    return mutationUserAction(
      request,
      id,
      permission: AdminPermissions.usersDisableEnable,
      action: 'admin.user.disable',
      handler: (reason, user) async {
        final adminId = currentAdminId(request);
        final adminRole = currentAdminRole(request);
        db.disableUser(id, reason: reason);
        writeAdminAuditLog(db, request,
            actorAdminId: adminId,
            actorRole: adminRole,
            action: 'admin.user.disable',
            targetType: 'user',
            targetId: id,
            reason: reason,
            outcome: 'success');
        incAdminMetric(request, 'admin_user_disable');
        return jsonResponse({
          'ok': true,
          'user': db.getUserForAdmin(id),
        });
      },
    );
  });

  authed.post('/users/<id>/enable', (Request request, String id) async {
    return mutationUserAction(
      request,
      id,
      permission: AdminPermissions.usersDisableEnable,
      action: 'admin.user.enable',
      handler: (reason, user) async {
        final adminId = currentAdminId(request);
        final adminRole = currentAdminRole(request);
        db.enableUser(id);
        writeAdminAuditLog(db, request,
            actorAdminId: adminId,
            actorRole: adminRole,
            action: 'admin.user.enable',
            targetType: 'user',
            targetId: id,
            reason: reason,
            outcome: 'success');
        incAdminMetric(request, 'admin_user_enable');
        return jsonResponse({
          'ok': true,
          'user': db.getUserForAdmin(id),
        });
      },
    );
  });

  authed.post('/users/<id>/revoke-sessions',
      (Request request, String id) async {
    return mutationUserAction(
      request,
      id,
      permission: AdminPermissions.usersRevokeSessions,
      action: 'admin.user.revoke_sessions',
      handler: (reason, user) async {
        final adminId = currentAdminId(request);
        final adminRole = currentAdminRole(request);
        db.revokeAllSessionsForUser(id);
        writeAdminAuditLog(db, request,
            actorAdminId: adminId,
            actorRole: adminRole,
            action: 'admin.user.revoke_sessions',
            targetType: 'user',
            targetId: id,
            reason: reason,
            outcome: 'success');
        incAdminMetric(request, 'admin_user_revoke_sessions');
        return jsonResponse({
          'ok': true,
          'userId': id,
          'sessionsRevoked': true,
        });
      },
    );
  });

  authed.post('/users/<id>/sessions/revoke',
      (Request request, String id) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request) ?? '';
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(adminRole, AdminPermissions.usersRevokeSessions)) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: adminRole,
          action: 'admin.authz.denied',
          targetType: 'user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.usersRevokeSessions,
            'action': 'admin.user.sessions.revoke',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final user = db.getUserForAdmin(id);
    if (user == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    final sessionId = body['sessionId'];
    if (sessionId != null && sessionId is! String) {
      return badRequest('sessionId must be a string');
    }
    if (sessionId is String && sessionId.isNotEmpty) {
      db.revokeSessionById(sessionId, userId: id);
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: adminRole,
          action: 'admin.user.revoke_session',
          targetType: 'session',
          targetId: sessionId,
          reason: reason,
          outcome: 'success',
          metadata: {'userId': id});
      incAdminMetric(request, 'admin_user_revoke_sessions');
      return jsonResponse({'ok': true, 'userId': id, 'sessionId': sessionId});
    }
    db.revokeAllSessionsForUser(id);
    writeAdminAuditLog(db, request,
        actorAdminId: adminId,
        actorRole: adminRole,
        action: 'admin.user.revoke_sessions',
        targetType: 'user',
        targetId: id,
        reason: reason,
        outcome: 'success');
    incAdminMetric(request, 'admin_user_revoke_sessions');
    return jsonResponse({'ok': true, 'userId': id, 'sessionsRevoked': true});
  });

  // Registrations waiting for an email code. The real registration id, the
  // password hash and the code hash never leave the database.
  authed.get('/registrations/pending', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.usersRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final qp = request.url.queryParameters;
    final query = qp['query']?.trim();
    final limit = int.tryParse(qp['limit'] ?? '50') ?? 50;
    final offset = int.tryParse(qp['offset'] ?? '0') ?? 0;
    if (limit < 1 || limit > 200) return badRequest('limit must be 1..200');
    if (offset < 0) return badRequest('offset must be >= 0');
    if (query != null && query.length > 128) {
      return badRequest('query is too long');
    }
    final page = db.listPendingRegistrationsForAdmin(
        query: query, limit: limit, offset: offset);
    return jsonResponse({
      'items': page.items,
      'total': page.total,
      'limit': limit,
      'offset': offset,
    });
  });

  authed.post('/registrations/pending/<id>/cancel',
      (Request request, String id) async {
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request) ?? '';
    void audit(String action, String outcome,
            {String? reason, Map<String, dynamic>? metadata}) =>
        writeAdminAuditLog(db, request,
            actorAdminId: adminId,
            actorRole: adminRole,
            action: action,
            targetType: 'pending_registration',
            targetId: id,
            reason: reason,
            outcome: outcome,
            metadata: metadata);

    if (id.length > 128) return badRequest('invalid id');
    const action = 'admin.registration.cancel';
    if (!AdminPermissions.allows(
        adminRole, AdminPermissions.usersDisableEnable)) {
      audit('admin.authz.denied', 'denied', metadata: {
        'permission': AdminPermissions.usersDisableEnable,
        'action': action,
      });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final String reason;
    try {
      reason = requireReason(await readJsonBody(request) ?? {});
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final email = db.cancelPendingRegistration(id);
    if (email == null) {
      return jsonResponse({'error': 'Not found', 'code': 'not_found'},
          statusCode: 404);
    }
    audit(action, 'success', reason: reason, metadata: {'email': email});
    return jsonResponse({'ok': true});
  });

  authed.get('/admin-users', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(role, AdminPermissions.adminUsersRead)) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: role,
          action: 'admin.authz.denied',
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersRead,
            'action': 'admin.admin_users.list',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final items = db.listAdminUsersForAdmin();
    return jsonResponse({'items': items});
  });

  authed.post('/admin-users', (Request request) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.create',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final username = body['username'];
    final password = body['password'];
    final role = body['role'];
    if (username is! String || username.trim().isEmpty) {
      return badRequest('username is required');
    }
    final normalized = username.trim().toLowerCase();
    if (normalized.length < 3 || normalized.length > 64) {
      return badRequest('username must be 3..64 chars');
    }
    if (!RegExp(r'^[a-z0-9._@-]+$').hasMatch(normalized)) {
      return badRequest('username has invalid characters');
    }
    if (password is! String || password.isEmpty) {
      return badRequest('password is required');
    }
    if (password.length < 12) {
      return badRequest('password must be at least 12 chars');
    }
    const allowedRoles = {'owner', 'ops', 'support_readonly', 'auditor'};
    if (role is! String || !allowedRoles.contains(role)) {
      return badRequest('role must be one of: owner, ops, support_readonly, auditor');
    }
    final existing = db.findAdminUserByUsername(normalized);
    if (existing != null) {
      return jsonResponse(
          {'error': 'Conflict', 'code': 'username_exists'}, statusCode: 409);
    }

    final id = randomHex(16);
    db.createAdminUser(
      id: id,
      username: normalized,
      passwordHash: hashAdminPassword(password),
      role: role,
      mustChangePassword: true,
    );
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.admin_user.create',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'username': normalized, 'role': role});
    final created = db.findAdminUserById(id);
    return jsonResponse({
      'ok': true,
      'admin': created == null ? {'id': id} : safeAdminJson(created),
    }, statusCode: 201);
  });

  authed.post('/admin-users/<id>/disable', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.disable',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    if (target.role == 'owner' && !target.isDisabled) {
      final activeOwners = db.countActiveOwners();
      if (activeOwners <= 1) {
        return jsonResponse(
          {'error': 'Cannot disable last active owner', 'code': 'last_owner'},
          statusCode: 409,
        );
      }
    }
    db.setAdminUserDisabled(id, disabled: true);
    db.revokeAllAdminSessionsForUser(id);
    db.clearAdminPendingLoginsForUser(id);
    db.clearAdminWebAuthnChallengesForUser(id);
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.admin_user.disable',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'targetUsername': target.username});
    final fresh = db.findAdminUserById(id) ?? target;
    return jsonResponse({'ok': true, 'admin': safeAdminJson(fresh), 'sessionsRevoked': true});
  });

  authed.post('/admin-users/<id>/enable', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.enable',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    db.setAdminUserDisabled(id, disabled: false);
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.admin_user.enable',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'targetUsername': target.username});
    final fresh = db.findAdminUserById(id) ?? target;
    return jsonResponse({'ok': true, 'admin': safeAdminJson(fresh)});
  });

  authed.post('/admin-users/<id>/role', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.role_change',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final role = body['role'];
    const allowedRoles = {'owner', 'ops', 'support_readonly', 'auditor'};
    if (role is! String || !allowedRoles.contains(role)) {
      return badRequest('role must be one of: owner, ops, support_readonly, auditor');
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    if (target.role == 'owner' && role != 'owner' && !target.isDisabled) {
      final activeOwners = db.countActiveOwners();
      if (activeOwners <= 1) {
        return jsonResponse(
          {'error': 'Cannot demote last active owner', 'code': 'last_owner'},
          statusCode: 409,
        );
      }
    }
    final oldRole = target.role;
    if (oldRole == role) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.admin_user.role_change',
          targetType: 'admin_user',
          targetId: id,
          reason: reason,
          outcome: 'success',
          metadata: {
            'targetUsername': target.username,
            'oldRole': oldRole,
            'newRole': role,
            'sessionsRevoked': false,
            'noop': true,
          });
      final fresh = db.findAdminUserById(id) ?? target;
      return jsonResponse({
        'ok': true,
        'admin': safeAdminJson(fresh),
        'sessionsRevoked': false,
        'noop': true,
      });
    }
    db.updateAdminUserRole(id, role);
    // Role change revokes target sessions (privilege change).
    db.revokeAllAdminSessionsForUser(id);
    db.clearAdminPendingLoginsForUser(id);
    db.clearAdminWebAuthnChallengesForUser(id);
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.admin_user.role_change',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {
          'targetUsername': target.username,
          'oldRole': oldRole,
          'newRole': role,
          'sessionsRevoked': true,
        });
    final fresh = db.findAdminUserById(id) ?? target;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      'sessionsRevoked': true,
    });
  });

  // Resetting oneself would skip the current password and second factor that
  // /me/password and the MFA endpoints ask for.
  Response useOwnAccount() => jsonResponse(
        {
          'error': 'Use your own security settings for your own account',
          'code': 'own_account',
        },
        statusCode: 409,
      );

  authed.post('/admin-users/<id>/reset-password', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.password_reset',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final password = body['password'];
    if (password is! String || password.isEmpty) {
      return badRequest('password is required');
    }
    if (password.length < 12) {
      return badRequest('password must be at least 12 chars');
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    if (target.id == actorId) return useOwnAccount();
    db.updateAdminUserPasswordHash(id, hashAdminPassword(password),
        mustChangePassword: true);
    db.revokeAllAdminSessionsForUser(id);
    db.clearAdminPendingLoginsForUser(id);
    db.clearAdminWebAuthnChallengesForUser(id);
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.admin_user.password_reset',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'targetUsername': target.username, 'sessionsRevoked': true});
    final fresh = db.findAdminUserById(id) ?? target;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      'sessionsRevoked': true,
    });
  });

  authed.post('/admin-users/<id>/reset-mfa', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.mfa.reset',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }

    if (target.id == actorId) return useOwnAccount();
    db.resetAdminMfaState(target.id);
    // A passkey is a second step too, and may be on the same lost phone.
    db.revokeAllAdminWebAuthnCredentials(target.id);
    db.revokeAllAdminSessionsForUser(target.id);
    db.clearAdminPendingLoginsForUser(target.id);
    db.clearAdminWebAuthnChallengesForUser(target.id);

    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.mfa.reset',
        targetType: 'admin_user',
        targetId: target.id,
        reason: reason,
        outcome: 'success',
        metadata: {
          'targetUsername': target.username,
          'sessionsRevoked': true,
        });

    final fresh = db.findAdminUserById(target.id) ?? target;
    return jsonResponse({
      'ok': true,
      'admin': safeAdminJson(fresh),
      'sessionsRevoked': true,
    });
  });

  authed.get('/admin-users/<id>/sessions', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    // Owner (or anyone with admin.sessions.read for target management) can list target sessions.
    // Support ops/auditor can read own sessions via /me/sessions; target listing is owner-only in this P0.
    final isSelf = actorId == id;
    final canReadTarget = AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage) ||
        (isSelf && AdminPermissions.allows(actorRole, AdminPermissions.adminSessionsRead));
    if (!canReadTarget) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.sessions.list',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    final items = db.listAdminSessionsForAdminUser(id);
    final currentSessionId = currentAdminSessionId(request);
    final mapped = items
        .map((s) => {
              ...s,
              'isCurrent': s['id'] == currentSessionId,
            })
        .toList();
    return jsonResponse({'adminUserId': id, 'items': mapped});
  });

  authed.post('/admin-users/<id>/revoke-sessions', (Request request, String id) async {
    final actorId = currentAdminId(request);
    final actorRole = currentAdminRole(request) ?? '';
    final currentSessionId = currentAdminSessionId(request);
    if (actorId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final isSelf = actorId == id;
    final canRevokeTarget = AdminPermissions.allows(actorRole, AdminPermissions.adminUsersManage) ||
        (isSelf && AdminPermissions.allows(actorRole, AdminPermissions.adminSessionsRevoke));
    if (!canRevokeTarget) {
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.authz.denied',
          targetType: 'admin_user',
          targetId: id,
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_user.sessions.revoke',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');
    final target = db.findAdminUserById(id);
    if (target == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }

    final sessionId = body['sessionId'];
    final allExceptCurrent = body['all_except_current'] == true || body['allExceptCurrent'] == true;
    if (sessionId != null && sessionId is! String) {
      return badRequest('sessionId must be a string');
    }

    if (sessionId is String && sessionId.isNotEmpty) {
      final ok = db.revokeAdminSessionById(sessionId, adminUserId: id);
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.session.revoke',
          targetType: 'admin_session',
          targetId: sessionId,
          reason: reason,
          outcome: ok ? 'success' : 'not_found',
          metadata: {'targetAdminId': id, 'self': isSelf});
      if (!ok) {
        return jsonResponse({'error': 'Not found'}, statusCode: 404);
      }
      return jsonResponse({'ok': true, 'sessionId': sessionId});
    }

    if (allExceptCurrent) {
      db.revokeAdminSessionsExcept(id, keepSessionId: isSelf ? currentSessionId : null);
      writeAdminAuditLog(db, request,
          actorAdminId: actorId,
          actorRole: actorRole,
          action: 'admin.session.revoke',
          targetType: 'admin_user',
          targetId: id,
          reason: reason,
          outcome: 'success',
          metadata: {'scope': 'all_except_current', 'self': isSelf});
      return jsonResponse({'ok': true, 'scope': 'all_except_current'});
    }

    db.revokeAllAdminSessionsForUser(id);
    writeAdminAuditLog(db, request,
        actorAdminId: actorId,
        actorRole: actorRole,
        action: 'admin.session.revoke',
        targetType: 'admin_user',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'scope': 'all', 'self': isSelf});
    return jsonResponse({'ok': true, 'scope': 'all', 'sessionsRevoked': true});
  });

  String? optFilterParam(
    Map<String, String> qp,
    String name, {
    int maxLen = 128,
    RegExp? allowedPattern,
  }) {
    final raw = qp[name];
    if (raw == null) return null;
    final v = raw.trim();
    if (v.isEmpty) return null;
    if (v.length > maxLen) {
      throw FormatException('$name is too long');
    }
    // Reject control chars/newlines to keep filters/log-safe.
    for (final codeUnit in v.codeUnits) {
      if (codeUnit < 0x20 || codeUnit == 0x7f) {
        throw FormatException('$name contains invalid characters');
      }
    }
    if (allowedPattern != null && !allowedPattern.hasMatch(v)) {
      throw FormatException('$name is invalid');
    }
    return v;
  }

  DateTime? parseFilterTime(Map<String, String> qp, String name) {
    final raw = qp[name];
    if (raw == null || raw.trim().isEmpty) return null;
    final v = raw.trim();
    if (v.length > 64) throw FormatException('$name is invalid');
    final dt = DateTime.tryParse(v);
    if (dt == null) throw FormatException('$name must be ISO8601 datetime');
    return dt.toUtc();
  }

  ({
    String? action,
    String? actorAdminId,
    String? targetType,
    String? targetId,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) parseAuditFilters(Map<String, String> qp) {
    final action = optFilterParam(qp, 'action',
        allowedPattern: RegExp(r'^[a-zA-Z0-9._:-]{1,128}$'));
    final actorAdminId = optFilterParam(qp, 'actorAdminId',
        allowedPattern: RegExp(r'^[a-zA-Z0-9._:-]{1,128}$'));
    final targetType = optFilterParam(qp, 'targetType',
        allowedPattern: RegExp(r'^[a-zA-Z0-9._:-]{1,128}$'));
    final targetId = optFilterParam(qp, 'targetId',
        allowedPattern: RegExp(r'^[a-zA-Z0-9._:@-]{1,128}$'));
    final outcome = optFilterParam(qp, 'outcome',
        allowedPattern: RegExp(r'^[a-zA-Z0-9._:-]{1,64}$'));
    final from = parseFilterTime(qp, 'from');
    final to = parseFilterTime(qp, 'to');
    if (from != null && to != null && from.isAfter(to)) {
      throw const FormatException('from must be <= to');
    }
    return (
      action: action,
      actorAdminId: actorAdminId,
      targetType: targetType,
      targetId: targetId,
      outcome: outcome,
      from: from,
      to: to,
    );
  }

  Map<String, dynamic> auditFiltersMeta(({
    String? action,
    String? actorAdminId,
    String? targetType,
    String? targetId,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) f) {
    return <String, dynamic>{
      if (f.action != null) 'action': f.action,
      if (f.actorAdminId != null) 'actorAdminId': f.actorAdminId,
      if (f.targetType != null) 'targetType': f.targetType,
      if (f.targetId != null) 'targetId': f.targetId,
      if (f.outcome != null) 'outcome': f.outcome,
      if (f.from != null) 'from': f.from!.toIso8601String(),
      if (f.to != null) 'to': f.to!.toIso8601String(),
    };
  }

  authed.get('/audit', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.auditRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final qp = request.url.queryParameters;
    final limit = int.tryParse(qp['limit'] ?? '100') ?? 100;
    final offset = int.tryParse(qp['offset'] ?? '0') ?? 0;
    if (limit < 1 || limit > 500) return badRequest('limit must be 1..500');
    if (offset < 0) return badRequest('offset must be >= 0');
    final ({
      String? action,
      String? actorAdminId,
      String? targetType,
      String? targetId,
      String? outcome,
      DateTime? from,
      DateTime? to,
    }) filters;
    try {
      filters = parseAuditFilters(qp);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }
    final items = db.listAdminAuditLogsFiltered(
      limit: limit,
      offset: offset,
      action: filters.action,
      actorAdminId: filters.actorAdminId,
      targetType: filters.targetType,
      targetId: filters.targetId,
      outcome: filters.outcome,
      from: filters.from,
      to: filters.to,
    );
    return jsonResponse({
      'items': items,
      'total': db.countAdminAuditLogsFiltered(
        action: filters.action,
        actorAdminId: filters.actorAdminId,
        targetType: filters.targetType,
        targetId: filters.targetId,
        outcome: filters.outcome,
        from: filters.from,
        to: filters.to,
      ),
      'limit': limit,
      'offset': offset,
      'filters': auditFiltersMeta(filters),
    });
  });

  authed.get('/audit/export', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final canExport = AdminPermissions.allows(role, AdminPermissions.auditExport) ||
        AdminPermissions.allows(role, AdminPermissions.adminUsersManage);
    if (!canExport) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: role,
          action: 'admin.authz.denied',
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.auditExport,
            'action': 'admin.audit.export',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }

    final qp = request.url.queryParameters;
    final format = (qp['format'] ?? 'jsonl').trim().toLowerCase();
    if (format != 'jsonl' && format != 'json') {
      return badRequest('format must be jsonl or json');
    }
    final limit = int.tryParse(qp['limit'] ?? '1000') ?? 1000;
    final offset = int.tryParse(qp['offset'] ?? '0') ?? 0;
    if (limit < 1 || limit > 5000) return badRequest('limit must be 1..5000');
    if (offset < 0) return badRequest('offset must be >= 0');

    final ({
      String? action,
      String? actorAdminId,
      String? targetType,
      String? targetId,
      String? outcome,
      DateTime? from,
      DateTime? to,
    }) filters;
    try {
      filters = parseAuditFilters(qp);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    final items = db.listAdminAuditLogsFiltered(
      limit: limit,
      offset: offset,
      action: filters.action,
      actorAdminId: filters.actorAdminId,
      targetType: filters.targetType,
      targetId: filters.targetId,
      outcome: filters.outcome,
      from: filters.from,
      to: filters.to,
    );

    // Audit the export action (metadata only, no exported content).
    writeAdminAuditLog(db, request,
        actorAdminId: adminId,
        actorRole: role,
        action: 'admin.audit.export',
        targetType: 'admin_audit_log',
        targetId: null,
        outcome: 'success',
        metadata: {
          'format': format,
          'limit': limit,
          'offset': offset,
          'rowCount': items.length,
          ...auditFiltersMeta(filters),
        });

    if (format == 'json') {
      return jsonResponse({
        'items': items,
        'limit': limit,
        'offset': offset,
        'filters': auditFiltersMeta(filters),
        'format': 'json',
      });
    }

    final sb = StringBuffer();
    for (final item in items) {
      sb.writeln(jsonEncode(item));
    }
    return Response.ok(
      sb.toString(),
      headers: const {
        'content-type': 'application/x-ndjson; charset=utf-8',
        'cache-control': 'no-store',
      },
    );
  });

  authed.post('/audit/prune', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    // Destructive retention operation: owner-only (admin.users.manage).
    if (!AdminPermissions.allows(role, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: role,
          action: 'admin.authz.denied',
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.audit.prune',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    final retentionDays = config.adminAuditRetentionDays;
    if (retentionDays <= 0) {
      return jsonResponse({
        'error': 'Audit retention pruning is disabled',
        'code': 'audit_prune_disabled',
      }, statusCode: 409);
    }

    final cutoff = DateTime.now().toUtc().subtract(Duration(days: retentionDays));
    final deleted = db.pruneAdminAuditLogs(retentionDays: retentionDays);

    // Audit the prune result (metadata/counts only). This is a normal insert.
    writeAdminAuditLog(db, request,
        actorAdminId: adminId,
        actorRole: role,
        action: 'admin.audit.prune',
        targetType: 'admin_audit_log',
        targetId: null,
        reason: reason,
        outcome: 'success',
        metadata: {
          'deletedCount': deleted,
          'retentionDays': retentionDays,
          'cutoff': cutoff.toIso8601String(),
        });

    return jsonResponse({
      'ok': true,
      'deletedCount': deleted,
      'retentionDays': retentionDays,
      'cutoff': cutoff.toIso8601String(),
    });
  });

  authed.get('/overview', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.metricsRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final now = DateTime.now().toUtc();
    final ready = db.isReady();
    final metrics = request.context[metricsContextKey];
    final emails = metrics is AppMetrics ? metrics : AppMetrics();
    final overview = db.getAdminOverview(now);
    return jsonResponse({
      'generated_at': now.toIso8601String(),
      'service': {
        'status': ready ? 'ok' : 'degraded',
        'db': ready ? 'ok' : 'unavailable',
        'version': config.version,
        'started_at': startedAt.toIso8601String(),
        'uptime_seconds': now.difference(startedAt).inSeconds,
      },
      ...overview,
      'email': {
        'configured': config.resendApiKey != null,
        'accepted': emails.emailsAccepted,
        'failed': emails.emailsFailed,
        'last_accepted_at': emails.lastEmailAcceptedAt?.toIso8601String(),
        'last_failed_at': emails.lastEmailFailedAt?.toIso8601String(),
      },
      'security': {
        'mfa_required': config.adminMfaRequired,
        ...overview['security'] as Map<String, dynamic>,
      },
    });
  });

  authed.get('/metrics', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.metricsRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final metrics = request.context[metricsContextKey];
    final counts = db.getAdminConsoleCounts();
    return jsonResponse({
      'status': db.isReady() ? 'ready' : 'not_ready',
      'db': db.isReady() ? 'ok' : 'unavailable',
      'metrics': metrics is AppMetrics ? metrics.toJson() : <String, Object?>{},
      'counts': counts,
      // Safe metadata only; no secrets/ciphertext.
    });
  });

  authed.get('/abuse/summary', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.metricsRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final now = DateTime.now().toUtc();
    final since24h = now.subtract(const Duration(hours: 24));
    final metrics = request.context[metricsContextKey];
    final metricsJson =
        metrics is AppMetrics ? metrics.toJson() : <String, Object?>{};

    // Safe aggregate audit counts (metadata only) for auth/admin failures.
    final grouped = db.countAdminAuditActionsSince(since24h, limit: 500);
    bool isFailureOutcome(String? outcome) {
      final o = (outcome ?? '').toLowerCase();
      return o == 'failure' || o == 'denied' || o == 'error';
    }
    bool isAuthOrAbuseAction(String? action) {
      final a = action ?? '';
      return a.contains('login') ||
          a.contains('mfa') ||
          a.contains('passkey') ||
          a.contains('authz') ||
          a.contains('rate') ||
          a.contains('disable') ||
          a.contains('revoke') ||
          a.contains('reset');
    }

    final failures = <Map<String, dynamic>>[];
    var totalFailures24h = 0;
    var authFailures24h = 0;
    for (final row in grouped) {
      final action = row['action'] as String?;
      final outcome = row['outcome'] as String?;
      final count = (row['count'] as int?) ?? 0;
      if (isFailureOutcome(outcome)) {
        totalFailures24h += count;
        if (isAuthOrAbuseAction(action)) authFailures24h += count;
        if (isAuthOrAbuseAction(action)) {
          failures.add({
            'action': action,
            'outcome': outcome,
            'count': count,
          });
        }
      }
    }

    // Small named-metric extraction (safe counters only).
    final named = (metricsJson['named'] is Map)
        ? Map<String, dynamic>.from(metricsJson['named'] as Map)
        : <String, dynamic>{};
    int namedInt(String key) {
      final v = named[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return 0;
    }

    return jsonResponse({
      'window': {
        'since': since24h.toIso8601String(),
        'until': now.toIso8601String(),
        'hours': 24,
      },
      'metrics': {
        'requestsTotal': metricsJson['requests_total'] ?? 0,
        'responses4xx': metricsJson['responses_4xx'] ?? 0,
        'responses5xx': metricsJson['responses_5xx'] ?? 0,
        'responses401': metricsJson['responses_401'] ?? 0,
        'responses403': metricsJson['responses_403'] ?? 0,
        'responses429': metricsJson['responses_429'] ?? 0,
        'rateLimitStoreErrors': metricsJson['rate_limit_store_errors'] ?? 0,
        'requestTimeouts': metricsJson['request_timeouts'] ?? 0,
        'adminLoginFailures': namedInt('admin_login_failures'),
        'adminLoginSuccess': namedInt('admin_login_success'),
        'adminPasskeyRegisterFailures':
            namedInt('admin_passkey_register_failure'),
        'adminPasskeyRegisterSuccess':
            namedInt('admin_passkey_register_success'),
      },
      'auditFailures24h': {
        'totalFailures': totalFailures24h,
        'authRelatedFailures': authFailures24h,
        'items': failures.take(100).toList(),
      },
      // Metadata only. No IPs, no tokens, no secrets, no ciphertext.
    });
  });

  authed.get('/config', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.adminConfigRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    return jsonResponse({
      'adminConsoleEnabled': config.adminConsoleEnabled,
      'adminMfaRequired': config.adminMfaRequired,
      'adminMfaIssuerSet': config.adminMfaIssuer.trim().isNotEmpty,
      'adminPasskeysEnabled': config.adminPasskeysEnabled,
      'adminPasskeyPasswordlessEnabled': config.adminPasskeyPasswordlessEnabled,
      'adminPasskeyRpIdSet': config.adminPasskeyRpId.trim().isNotEmpty,
      'adminPasskeyRpNameSet': config.adminPasskeyRpName.trim().isNotEmpty,
      'adminPasskeyOriginsConfigured': config.adminPasskeyOrigins.isNotEmpty,
      'adminPasskeyOriginsCount': config.adminPasskeyOrigins.length,
      'adminPasskeyChallengeTtlSeconds': config.adminPasskeyChallengeTtlSeconds,
      'adminAccessTokenTtlSeconds': config.adminAccessTokenTtlSeconds,
      'adminAuditRetentionDays': config.adminAuditRetentionDays,
      'rateLimit': {
        'adminAuth': {
          'maxRequests': config.adminAuthRateLimit.maxRequests,
          'windowSeconds': config.adminAuthRateLimit.windowSeconds,
        },
        'adminMfa': {
          'maxRequests': config.adminMfaRateLimit.maxRequests,
          'windowSeconds': config.adminMfaRateLimit.windowSeconds,
        },
        'admin': {
          'maxRequests': config.adminRateLimit.maxRequests,
          'windowSeconds': config.adminRateLimit.windowSeconds,
        },
      },
      'adminMfaLockout': {
        'maxAttempts': config.adminMfaMaxAttempts,
        'lockMinutes': config.adminMfaLockMinutes,
      },
      // Explicitly no secrets: no passwords, keys, tokens, origins values, RP ID value.
    });
  });

  authed.get('/feature-flags', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.adminConfigRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    return jsonResponse({
      'flags': {
        'adminConsoleEnabled': config.adminConsoleEnabled,
        'adminMfaRequired': config.adminMfaRequired,
        'adminPasskeysEnabled': config.adminPasskeysEnabled,
        'adminPasskeyPasswordlessEnabled': config.adminPasskeyPasswordlessEnabled,
        'adminAuditRetentionDays': config.adminAuditRetentionDays,
        'adminAuditRetentionEnabled': config.adminAuditRetentionDays > 0,
      },
      // Safe runtime flags only; no secrets.
    });
  });

  authed.get('/health', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    if (!AdminPermissions.allows(role, AdminPermissions.healthRead)) {
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final metrics = request.context[metricsContextKey];
    return jsonResponse({
      'status': db.isReady() ? 'ready' : 'not_ready',
      'service': 'cotton-backend',
      'db': db.isReady() ? 'ok' : 'unavailable',
      'adminConsoleEnabled': config.adminConsoleEnabled,
      if (metrics is AppMetrics) 'metrics': metrics.toJson(),
      // Safe metadata only; no secrets/ciphertext.
    });
  });

  // --- WebAuthn passkeys (authenticated, admin auth only) ---

  authed.post('/auth/passkey/register/options', (Request request) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    if (config.adminPasskeyRpId.isEmpty || config.adminPasskeyOrigins.isEmpty) {
      return passkeyConfigError('Passkey RP/origin is not configured');
    }
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }

    final challenge = passkeyService.generateChallengeB64Url();
    final challengeId = randomHex(16);
    final expiresAt = DateTime.now().toUtc().add(
          Duration(seconds: config.adminPasskeyChallengeTtlSeconds),
        );
    db.insertAdminWebAuthnChallenge(
      id: challengeId,
      adminUserId: admin.id,
      sessionPurpose: 'registration',
      challengeHash: passkeyService.hashChallenge(challenge),
      rpId: config.adminPasskeyRpId,
      origin: config.adminPasskeyOrigins.first,
      userVerification: 'required',
      expiresAt: expiresAt,
      metadataJson: jsonEncode({'sessionId': currentAdminSessionId(request)}),
    );

    final existing = db.listAdminWebAuthnCredentials(admin.id);
    final options = passkeyService.buildRegistrationOptions(
      challengeB64Url: challenge,
      rpId: config.adminPasskeyRpId,
      rpName: config.adminPasskeyRpName,
      admin: admin,
      existingCredentials: existing,
    );

    writeAdminAuditLog(db, request,
        actorAdminId: admin.id,
        actorRole: currentAdminRole(request),
        action: 'admin.passkey.register_options',
        targetType: 'admin_user',
        targetId: admin.id,
        outcome: 'success',
        metadata: {'challengeId': challengeId});

    return jsonResponse({
      'ok': true,
      'challengeId': challengeId,
      'options': options,
    });
  });

  authed.post('/auth/passkey/register/verify', (Request request) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    if (config.adminPasskeyRpId.isEmpty || config.adminPasskeyOrigins.isEmpty) {
      return passkeyConfigError('Passkey RP/origin is not configured');
    }
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final admin = db.findAdminUserById(adminId);
    if (admin == null || admin.isDisabled) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final challengeId = body['challengeId'];
    final credential = body['credential'];
    final name = body['name'];
    if (challengeId is! String || challengeId.isEmpty) {
      return badRequest('challengeId is required');
    }
    if (credential is! Map) {
      return badRequest('credential is required');
    }
    if (name != null && name is! String) {
      return badRequest('name must be a string');
    }
    final label = (name as String?)?.trim();
    if (label != null && label.length > 64) {
      return badRequest('name is too long');
    }

    final challenge = db.getAdminWebAuthnChallenge(challengeId);
    if (challenge == null ||
        challenge.usedAt != null ||
        challenge.expiresAt.isBefore(DateTime.now().toUtc()) ||
        challenge.sessionPurpose != 'registration' ||
        challenge.adminUserId != admin.id) {
      return jsonResponse(
          {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
          statusCode: 400);
    }

    // The clientDataJSON carries the challenge; verify hash matches stored hash.
    final response = credential['response'];
    if (response is! Map) return badRequest('credential.response is required');
    final clientDataJsonB64 = response['clientDataJSON'];
    if (clientDataJsonB64 is! String) return badRequest('clientDataJSON is required');
    String challengeValue;
    try {
      final decoded = jsonDecode(utf8.decode(b64urlDecodeForRoute(clientDataJsonB64)));
      challengeValue = (decoded as Map)['challenge'] as String;
    } catch (_) {
      return badRequest('Invalid clientDataJSON');
    }
    if (passkeyService.hashChallenge(challengeValue) != challenge.challengeHash) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: adminRole,
          action: 'admin.passkey.register.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'challenge_mismatch'});
      return jsonResponse(
          {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
          statusCode: 400);
    }

    try {
      final verified = await passkeyService.verifyRegistration(
        credential: Map<String, dynamic>.from(credential),
        expectedChallengeB64Url: challengeValue,
        expectedRpId: config.adminPasskeyRpId,
        allowedOrigins: config.adminPasskeyOrigins.toSet(),
      );

      final existing = db.getAdminWebAuthnCredentialByCredentialId(
          verified.credentialIdB64);
      if (existing != null) {
        return jsonResponse(
            {'error': 'Credential already registered', 'code': 'credential_exists'},
            statusCode: 409);
      }

      if (!db.consumeAdminWebAuthnChallenge(challengeId,
          adminUserId: admin.id, purpose: 'registration')) {
        return jsonResponse(
            {'error': 'Invalid or expired challenge', 'code': 'invalid_challenge'},
            statusCode: 400);
      }

      final credentialId = randomHex(16);
      db.insertAdminWebAuthnCredential(
        id: credentialId,
        adminUserId: admin.id,
        credentialIdB64: verified.credentialIdB64,
        publicKeyCborB64: verified.publicKeyCborB64,
        publicKeyAlg: verified.publicKeyAlg,
        signCount: verified.signCount,
        transportsJson: AdminPasskeyService.encodeTransports(verified.transports),
        aaguid: verified.aaguid,
        name: (label == null || label.isEmpty) ? null : label,
      );

      final saved = db.getAdminWebAuthnCredentialById(credentialId,
          adminUserId: admin.id);
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: adminRole,
          action: 'admin.passkey.register.success',
          targetType: 'admin_webauthn_credential',
          targetId: credentialId,
          outcome: 'success',
          metadata: {
            'credentialId': credentialId,
            'alg': verified.publicKeyAlg,
            'transports': verified.transports,
            'aaguidPresent': verified.aaguid.isNotEmpty,
          });
      incAdminMetric(request, 'admin_passkey_register_success');

      return jsonResponse({
        'ok': true,
        'credential': saved == null ? {'id': credentialId} : passkeyCredentialJson(saved),
      });
    } catch (e) {
      writeAdminAuditLog(db, request,
          actorAdminId: admin.id,
          actorRole: adminRole,
          action: 'admin.passkey.register.failure',
          targetType: 'admin_user',
          targetId: admin.id,
          outcome: 'failure',
          metadata: {'reason': 'verification_failed'});
      incAdminMetric(request, 'admin_passkey_register_failure');
      return jsonResponse(
          {'error': 'Passkey verification failed', 'code': 'invalid_credential'},
          statusCode: 400);
    }
  });

  authed.get('/auth/passkey/credentials', (Request request) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final items = db
        .listAdminWebAuthnCredentials(adminId)
        .map(passkeyCredentialJson)
        .toList();
    return jsonResponse({'items': items});
  });

  authed.delete('/auth/passkey/credentials/<id>', (Request request, String id) async {
    if (!config.adminPasskeysEnabled) return passkeysDisabled();
    final adminId = currentAdminId(request);
    final adminRole = currentAdminRole(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (id.isEmpty || id.length > 128) return badRequest('invalid id');

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    final String reason;
    try {
      reason = requireReason(body);
    } on FormatException catch (e) {
      return badRequest(e.message);
    }

    final existing = db.getAdminWebAuthnCredentialById(id, adminUserId: adminId);
    if (existing == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    if (existing.isRevoked) {
      return jsonResponse({'ok': true});
    }

    // Policy guard: if MFA is required and this is the last passkey and no TOTP
    // is enabled, block deletion to avoid lockout.
    final admin = db.findAdminUserById(adminId);
    if (admin == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final active = db.listAdminWebAuthnCredentials(adminId);
    if (config.adminMfaRequired && !admin.mfaEnabled && active.length <= 1) {
      return jsonResponse(
        {
          'error': 'Cannot remove last passkey while MFA is required and TOTP is not enabled',
          'code': 'last_mfa_factor',
        },
        statusCode: 409,
      );
    }

    final ok = db.revokeAdminWebAuthnCredential(id, adminUserId: adminId);
    if (!ok) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }

    // Revoke other sessions after credential removal (sensitive auth change).
    db.revokeAdminSessionsExcept(adminId, keepSessionId: currentAdminSessionId(request));

    writeAdminAuditLog(db, request,
        actorAdminId: adminId,
        actorRole: adminRole,
        action: 'admin.passkey.revoke',
        targetType: 'admin_webauthn_credential',
        targetId: id,
        reason: reason,
        outcome: 'success',
        metadata: {'credentialId': id});
    incAdminMetric(request, 'admin_passkey_revoke');

    return jsonResponse({'ok': true});
  });

  // Mount authenticated routes behind requireAdmin (session validation). RBAC is
  // enforced per endpoint for clear deny-by-default behavior.
  router.mount(
    '/',
    Pipeline()
        .addMiddleware(requireAdmin(db))
        .addMiddleware(requireAdminPasswordChangePolicy())
        .addMiddleware(requireAdminMfaPolicy(mfaRequired: config.adminMfaRequired))
        .addHandler(authed.call),
  );
}
