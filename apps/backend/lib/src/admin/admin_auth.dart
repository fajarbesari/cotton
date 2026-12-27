import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

import '../auth.dart';
import '../config.dart';
import '../db.dart';
import '../http.dart';
import '../metrics.dart';

const adminIdContextKey = 'cotton.adminId';
const adminRoleContextKey = 'cotton.adminRole';
const adminSessionIdContextKey = 'cotton.adminSessionId';
const adminMfaEnabledContextKey = 'cotton.adminMfaEnabled';
const adminMustChangePasswordContextKey = 'cotton.adminMustChangePassword';

/// RBAC permissions (deny by default).
class AdminPermissions {
  static const usersRead = 'users.read';
  static const usersSessionsRead = 'users.sessions.read';
  static const usersDisableEnable = 'users.disable_enable';
  static const usersRevokeSessions = 'users.revoke_sessions';
  static const auditRead = 'audit.read';
  static const auditExport = 'audit.export';
  static const healthRead = 'health.read';
  static const metricsRead = 'metrics.read';
  static const adminUsersRead = 'admin.users.read';
  static const adminUsersManage = 'admin.users.manage';
  static const adminSessionsRead = 'admin.sessions.read';
  static const adminSessionsRevoke = 'admin.sessions.revoke';
  static const adminConfigRead = 'admin.config.read';

  static const Map<String, Set<String>> rolePermissions = {
    'owner': {
      usersRead,
      usersSessionsRead,
      usersDisableEnable,
      usersRevokeSessions,
      auditRead,
      auditExport,
      healthRead,
      metricsRead,
      adminUsersRead,
      adminUsersManage,
      adminSessionsRead,
      adminSessionsRevoke,
      adminConfigRead,
    },
    'ops': {
      usersRead,
      usersSessionsRead,
      usersDisableEnable,
      usersRevokeSessions,
      auditRead,
      healthRead,
      metricsRead,
      adminUsersRead,
      // ops: self-session management is enforced by route-level self checks
      adminSessionsRead,
      adminSessionsRevoke,
      adminConfigRead,
    },
    'support_readonly': {
      usersRead,
      usersSessionsRead,
      usersDisableEnable,
      usersRevokeSessions,
      adminSessionsRead,
      adminSessionsRevoke,
      // no audit.read / metrics.read / admin management by default
    },
    'auditor': {
      auditRead,
      auditExport,
      healthRead,
      metricsRead,
      adminUsersRead,
      adminSessionsRead,
      adminConfigRead,
      // read-only; no mutations
    },
  };

  static bool allows(String role, String permission) {
    final perms = rolePermissions[role];
    if (perms == null) return false;
    return perms.contains(permission);
  }
}

String? currentAdminId(Request request) =>
    request.context[adminIdContextKey] as String?;
String? currentAdminRole(Request request) =>
    request.context[adminRoleContextKey] as String?;
String? currentAdminSessionId(Request request) =>
    request.context[adminSessionIdContextKey] as String?;
bool currentAdminMfaEnabled(Request request) =>
    request.context[adminMfaEnabledContextKey] == true;
bool currentAdminMustChangePassword(Request request) =>
    request.context[adminMustChangePasswordContextKey] == true;

String? adminBearerToken(Request request) {
  final auth = request.headers['authorization'] ?? '';
  if (!auth.startsWith('Bearer ')) return null;
  final token = auth.substring(7).trim();
  return token.isEmpty ? null : token;
}

Middleware requireAdmin(AppDb db, {String? permission}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final token = adminBearerToken(request);
      if (token == null) {
        return jsonResponse(
          {'error': 'Missing bearer token', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      final session = db.adminSessionForTokenHash(hashToken(token));
      if (session == null) {
        return jsonResponse(
          {'error': 'Invalid or expired admin session', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      final admin = db.findAdminUserById(session.adminUserId);
      if (admin == null || admin.isDisabled) {
        return jsonResponse(
          {'error': 'Invalid admin session', 'code': 'unauthorized'},
          statusCode: 401,
        );
      }
      if (permission != null &&
          !AdminPermissions.allows(admin.role, permission)) {
        _auditBestEffort(db, request,
            actorAdminId: admin.id,
            actorRole: admin.role,
            action: 'admin.authz.denied',
            outcome: 'denied',
            metadata: {
              'permission': permission,
              'path': '/${request.url.path}'
            });
        return jsonResponse(
          {'error': 'Forbidden', 'code': 'forbidden'},
          statusCode: 403,
        );
      }
      final authed = request.change(context: {
        ...request.context,
        adminIdContextKey: admin.id,
        adminRoleContextKey: admin.role,
        adminSessionIdContextKey: session.id,
        adminMfaEnabledContextKey: admin.mfaEnabled,
        adminMustChangePasswordContextKey: admin.mustChangePassword,
      });
      return innerHandler(authed);
    };
  };
}

/// Hash/verify helpers reuse the same Argon2id policy as end-user auth.
String hashAdminPassword(String password) => hashPassword(password);
bool verifyAdminPassword(String password, String stored) =>
    verifyPassword(password, '', stored);
bool needsAdminPasswordRehash(String stored) => needsPasswordRehash(stored);

const minAdminPasswordLength = 12;

/// Creates the first owner from ADMIN_BOOTSTRAP_*. Does nothing once an owner
/// exists, so a bootstrap password left in the environment opens nothing.
bool bootstrapAdminOwner(AppDb db, AppConfig config) {
  final username = config.adminBootstrapUsername?.trim().toLowerCase();
  final password = config.adminBootstrapPassword;
  if (username == null || password == null || db.hasAdminOwner()) return false;
  if (db.findAdminUserByUsername(username) != null) return false;
  final id = randomHex(16);
  db.createAdminUser(
    id: id,
    username: username,
    passwordHash: hashAdminPassword(password),
    role: 'owner',
    mustChangePassword: true,
  );
  db.insertAdminAuditLog(AdminAuditRecord(
    id: randomHex(16),
    createdAt: DateTime.now().toUtc(),
    action: 'admin.bootstrap.owner_created',
    targetType: 'admin_user',
    targetId: id,
    outcome: 'success',
  ));
  return true;
}

/// While somebody else chose the admin's password, only replacing it works.
/// Login/logout are outside the authenticated mount and are unaffected.
Middleware requireAdminPasswordChangePolicy() {
  return (Handler innerHandler) {
    return (Request request) async {
      if (!currentAdminMustChangePassword(request)) return innerHandler(request);
      const allowed = {'me', 'me/password'};
      if (allowed.contains(request.url.path)) return innerHandler(request);
      return jsonResponse(
        {
          'error': 'Change your password first',
          'code': 'password_change_required',
        },
        statusCode: 403,
      );
    };
  };
}

/// When [mfaRequired] is true, admins who have not enabled MFA may only access
/// a small allowlist (me + MFA enroll/confirm) so they can bootstrap MFA.
/// Login/logout are outside the authenticated mount and are unaffected.
Middleware requireAdminMfaPolicy({required bool mfaRequired}) {
  return (Handler innerHandler) {
    return (Request request) async {
      if (!mfaRequired) return innerHandler(request);
      if (currentAdminMfaEnabled(request)) return innerHandler(request);
      // Not MFA-enabled: only allow bootstrap-safe endpoints.
      final path = request.url.path; // relative to mount
      const allowed = {'me', 'auth/mfa/enroll', 'auth/mfa/confirm'};
      if (allowed.contains(path)) return innerHandler(request);
      // A required password change comes before enrollment.
      if (path == 'me/password' && currentAdminMustChangePassword(request)) {
        return innerHandler(request);
      }
      return jsonResponse(
        {
          'error': 'Multi-factor authentication is required',
          'code': 'mfa_required',
        },
        statusCode: 403,
      );
    };
  };
}

Map<String, dynamic> adminProfileJson(AdminUserRecord admin) => {
      'id': admin.id,
      'username': admin.username,
      'role': admin.role,
      'createdAt': admin.createdAt.toUtc().toIso8601String(),
      'lastLoginAt': admin.lastLoginAt?.toUtc().toIso8601String(),
      'mfa_enabled': admin.mfaEnabled,
    };

/// Generates human-readable one-time recovery codes. Returned ONCE to the admin;
/// only hashes are persisted.
List<String> generateAdminRecoveryCodes({int count = 8}) {
  final rng = Random.secure();
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  String one() {
    final chars =
        List<String>.generate(10, (_) => alphabet[rng.nextInt(alphabet.length)]);
    final raw = chars.join();
    return '${raw.substring(0, 5)}-${raw.substring(5)}';
  }
  return List<String>.generate(count, (_) => one());
}

/// Hashes a recovery code for storage/lookup. Never store plaintext.
String hashAdminRecoveryCode(String code) {
  final normalized = code
      .trim()
      .toUpperCase()
      .replaceAll(' ', '')
      .replaceAll('-', '');
  return sha256.convert(utf8.encode(normalized)).toString();
}

void _auditBestEffort(
  AppDb db,
  Request request, {
  String? actorAdminId,
  String? actorRole,
  required String action,
  String? targetType,
  String? targetId,
  String? reason,
  required String outcome,
  Map<String, dynamic>? metadata,
}) {
  try {
    writeAdminAuditLog(
      db,
      request,
      actorAdminId: actorAdminId,
      actorRole: actorRole,
      action: action,
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      outcome: outcome,
      metadata: metadata,
    );
  } catch (_) {
    // best-effort for non-mutation authz denies
  }
}

/// Writes an admin audit log record. Metadata must be safe (no secrets/ciphertext).
void writeAdminAuditLog(
  AppDb db,
  Request request, {
  String? actorAdminId,
  String? actorRole,
  required String action,
  String? targetType,
  String? targetId,
  String? reason,
  required String outcome,
  Map<String, dynamic>? metadata,
}) {
  final safeMetadata = _sanitizeMetadata(metadata);
  db.insertAdminAuditLog(AdminAuditRecord(
    id: randomHex(16),
    createdAt: DateTime.now().toUtc(),
    actorAdminId: actorAdminId,
    actorRole: actorRole,
    action: action,
    targetType: targetType,
    targetId: targetId,
    reason: reason,
    requestId: request.context['cotton.requestId'] as String?,
    ip: _requestIp(request),
    outcome: outcome,
    metadataJson: safeMetadata == null ? null : jsonEncode(safeMetadata),
  ));
}

String? _requestIp(Request request) {
  // Minimal metadata only. Correlate full client IP via reverse-proxy logs using requestId.
  // Cloudflare sets this itself; the first X-Forwarded-For entry can be made up
  // by the client.
  final cf = request.headers['cf-connecting-ip']?.trim();
  if (cf != null && cf.isNotEmpty) {
    return cf.length > 64 ? cf.substring(0, 64) : cf;
  }
  final xff = request.headers['x-forwarded-for'];
  if (xff != null && xff.trim().isNotEmpty) {
    final v = xff.split(',').first.trim();
    if (v.length <= 64) return v;
    return v.substring(0, 64);
  }
  return null;
}

const _forbiddenMetadataKeys = {
  'password',
  'password_hash',
  'passwordHash',
  'token',
  'accessToken',
  'refreshToken',
  'authorization',
  'secret',
  'secretKey',
  'secret_key',
  'amk',
  'dek',
  'kek',
  'amk_nonce',
  'amk_cipher_text',
  'amk_mac',
  'kdf_salt',
  'kdf_params',
  'cipherText',
  'cipher_text',
  'nonce',
  'mac',
  'plaintext',
  'note',
  'pin',
  'dek_wrap_nonce',
  'dek_wrap_cipher_text',
  'dek_wrap_mac',
  // MFA / TOTP secrets and codes must never be logged/audited.
  'otp',
  'code',
  'totp',
  'mfa_secret',
  'mfaSecret',
  'mfa_pending_secret',
  'mfaPendingSecret',
  'otpauth_uri',
  'otpauthUri',
  'secret_base32',
  'secretBase32',
  // WebAuthn/passkey sensitive material (never log/audit).
  'clientDataJSON',
  'attestationObject',
  'authenticatorData',
  'signature',
  'publicKey',
  'public_key',
  'public_key_cbor',
  'publicKeyCbor',
  'credentialPublicKey',
  'rawId',
  'challenge',
};

Map<String, dynamic>? _sanitizeMetadata(Map<String, dynamic>? metadata) {
  if (metadata == null) return null;
  final out = <String, dynamic>{};
  for (final entry in metadata.entries) {
    if (_forbiddenMetadataKeys.contains(entry.key)) continue;
    final v = entry.value;
    if (v == null || v is num || v is bool) {
      out[entry.key] = v;
    } else if (v is String) {
      out[entry.key] = v.length > 200 ? v.substring(0, 200) : v;
    } else {
      // Drop complex values to avoid accidental leakage.
      out[entry.key] = '[omitted]';
    }
  }
  if (out.isEmpty) return null;
  final encoded = jsonEncode(out);
  if (encoded.length > 1024) {
    return {'truncated': true};
  }
  return out;
}

void incAdminMetric(Request request, String name) {
  final metrics = request.context[metricsContextKey];
  if (metrics is AppMetrics) metrics.incNamed(name);
}
