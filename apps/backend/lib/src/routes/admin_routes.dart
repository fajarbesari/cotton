import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../admin/admin_auth.dart';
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

  Map<String, dynamic> safeAdminJson(AdminUserRecord admin) =>
      adminProfileJson(admin);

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
    if (admin == null ||
        admin.isDisabled ||
        !verifyAdminPassword(password, admin.passwordHash)) {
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
      var mfaOk = false;
      var mfaMethod = 'totp';
      if (otp is String && otp.trim().isNotEmpty) {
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
          {'error': 'Invalid credentials', 'code': 'invalid_credentials'},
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
    return jsonResponse({'admin': safeAdminJson(admin)});
  });

  // POST /admin/v1/auth/mfa/enroll (authed admin)
  // Generates a pending TOTP secret and returns it ONCE. Does not enable MFA.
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
        {'error': 'Invalid code', 'code': 'invalid_code'},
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
        metadata: {'reason': 'invalid_code', 'method': mfaMethod},
      );
      return jsonResponse(
        {'error': 'Invalid code', 'code': 'invalid_code'},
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
        metadata: {'reason': 'invalid_code', 'method': mfaMethod},
      );
      return jsonResponse(
        {'error': 'Invalid code', 'code': 'invalid_code'},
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
    final items = db.listUsersForAdmin(query: query, limit: limit, offset: offset);
    incAdminMetric(request, 'admin_user_lookup');
    return jsonResponse({
      'items': items,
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

  authed.get('/admin-users', (Request request) async {
    final role = currentAdminRole(request) ?? '';
    final adminId = currentAdminId(request);
    if (adminId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!AdminPermissions.allows(role, AdminPermissions.adminUsersManage)) {
      writeAdminAuditLog(db, request,
          actorAdminId: adminId,
          actorRole: role,
          action: 'admin.authz.denied',
          outcome: 'denied',
          metadata: {
            'permission': AdminPermissions.adminUsersManage,
            'action': 'admin.admin_users.list',
          });
      return jsonResponse({'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403);
    }
    final items = db.listAdminUsersForAdmin();
    return jsonResponse({'items': items});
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

    db.resetAdminMfaState(target.id);
    db.revokeAllAdminSessionsForUser(target.id);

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
    final items = db.listAdminAuditLogs(limit: limit, offset: offset);
    return jsonResponse({
      'items': items,
      'limit': limit,
      'offset': offset,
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

  // Mount authenticated routes behind requireAdmin (session validation). RBAC is
  // enforced per endpoint for clear deny-by-default behavior.
  router.mount(
    '/',
    Pipeline()
        .addMiddleware(requireAdmin(db))
        .addMiddleware(requireAdminMfaPolicy(mfaRequired: config.adminMfaRequired))
        .addHandler(authed.call),
  );
}
