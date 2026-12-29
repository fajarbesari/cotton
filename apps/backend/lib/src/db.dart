import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'admin/secret_cipher.dart';
import 'auth.dart' show hashToken;
import 'email_verification.dart';
import 'models/encryptbox.dart';

class AuthUserRecord {
  AuthUserRecord({
    required this.id,
    required this.username,
    required this.salt,
    required this.passwordHash,
    this.disabledAt,
    this.disabledReason,
  });
  final String id;
  final String username;
  final String salt;
  final String passwordHash;
  final DateTime? disabledAt;
  final String? disabledReason;

  bool get isDisabled => disabledAt != null;
}

class SessionRecord {
  SessionRecord({
    required this.id,
    required this.tokenHash,
    required this.userId,
    required this.createdAt,
    required this.expiresAt,
    this.deviceId,
    this.deviceName,
    this.lastSeenAt,
    this.revokedAt,
  });
  final String id;
  final String tokenHash;
  final String userId;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? deviceId;
  final String? deviceName;
  final DateTime? lastSeenAt;
  final DateTime? revokedAt;

  bool get isRevoked => revokedAt != null;
  bool get isExpired => expiresAt.isBefore(DateTime.now().toUtc());
  bool get isActive => !isRevoked && !isExpired;
}

class RefreshTokenRecord {
  RefreshTokenRecord({
    required this.tokenHash,
    required this.userId,
    required this.sessionId,
    required this.expiresAt,
    this.deviceId,
    this.revokedAt,
    this.replacedBy,
  });
  final String tokenHash;
  final String userId;
  final String? sessionId;
  final String? deviceId;
  final DateTime expiresAt;
  final DateTime? revokedAt;
  final String? replacedBy;
}

/// One end-to-end encrypted profile setting, such as the PIN or the avatar.
class UserSettingRecord {
  UserSettingRecord({
    required this.name,
    required this.nonce,
    required this.cipherText,
    required this.mac,
    required this.updatedAt,
    required this.revision,
  });

  final String name;
  final String nonce;
  final String cipherText;
  final String mac;
  final DateTime updatedAt;

  /// Counts the changes of one user's settings; orders pulls.
  final int revision;

  Map<String, dynamic> toJson() => {
        'name': name,
        'nonce': nonce,
        'cipherText': cipherText,
        'mac': mac,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'revision': revision,
      };
}

class UserKeyBundleRecord {
  UserKeyBundleRecord({
    required this.userId,
    required this.version,
    required this.kdfName,
    required this.kdfSalt,
    required this.kdfParams,
    required this.wrapAlg,
    required this.amkNonce,
    required this.amkCipherText,
    required this.amkMac,
    required this.createdAt,
    required this.updatedAt,
    this.rotatedAt,
    this.previousVersion,
  });

  final String userId;
  final int version;
  final String kdfName;
  final String kdfSalt;
  final Map<String, dynamic> kdfParams;
  final String wrapAlg;
  final String amkNonce;
  final String amkCipherText;
  final String amkMac;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? rotatedAt;
  final int? previousVersion;

  Map<String, dynamic> toJson() => {
        'version': version,
        'kdf_name': kdfName,
        'kdf_salt': kdfSalt,
        'kdf_params': kdfParams,
        'wrap_alg': wrapAlg,
        'amk_nonce': amkNonce,
        'amk_cipher_text': amkCipherText,
        'amk_mac': amkMac,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        if (rotatedAt != null)
          'rotated_at': rotatedAt!.toUtc().toIso8601String(),
        if (previousVersion != null) 'previous_version': previousVersion,
      };
}

class AdminUserRecord {
  AdminUserRecord({
    required this.id,
    required this.username,
    required this.passwordHash,
    required this.role,
    required this.createdAt,
    this.disabledAt,
    this.lastLoginAt,
    this.mfaSecret,
    this.mfaEnabledAt,
    this.mfaPendingSecret,
    this.mfaLastUsedStep,
    this.mfaFailedAttempts = 0,
    this.mfaLockedUntil,
    this.mustChangePassword = false,
  });
  final String id;
  final String username;
  final String passwordHash;
  final String role;
  final DateTime createdAt;
  final DateTime? disabledAt;
  final DateTime? lastLoginAt;
  // MFA secrets (TOTP base32). NEVER expose in API responses/logs.
  final String? mfaSecret;
  final DateTime? mfaEnabledAt;
  final String? mfaPendingSecret;
  // Replay guard: last accepted TOTP counter step.
  final int? mfaLastUsedStep;
  // Per-admin MFA verification lockout (attempt count never exposed in APIs).
  final int mfaFailedAttempts;
  final DateTime? mfaLockedUntil;
  // Set while the password was chosen by somebody else (bootstrap or an owner).
  final bool mustChangePassword;

  bool get isDisabled => disabledAt != null;
  bool get mfaEnabled => mfaSecret != null && mfaEnabledAt != null;
  bool get mfaLocked =>
      mfaLockedUntil != null && mfaLockedUntil!.isAfter(DateTime.now().toUtc());
}

class AdminSessionRecord {
  AdminSessionRecord({
    required this.tokenHash,
    required this.id,
    required this.adminUserId,
    required this.createdAt,
    required this.expiresAt,
    this.lastSeenAt,
    this.revokedAt,
  });
  final String tokenHash;
  final String id;
  final String adminUserId;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? lastSeenAt;
  final DateTime? revokedAt;

  bool get isRevoked => revokedAt != null;
  bool get isExpired => expiresAt.isBefore(DateTime.now().toUtc());
  bool get isActive => !isRevoked && !isExpired;
}

class AdminAuditRecord {
  AdminAuditRecord({
    required this.id,
    required this.createdAt,
    required this.action,
    required this.outcome,
    this.actorAdminId,
    this.actorRole,
    this.targetType,
    this.targetId,
    this.reason,
    this.requestId,
    this.ip,
    this.metadataJson,
  });
  final String id;
  final DateTime createdAt;
  final String? actorAdminId;
  final String? actorRole;
  final String action;
  final String? targetType;
  final String? targetId;
  final String? reason;
  final String? requestId;
  final String? ip;
  final String outcome;
  final String? metadataJson;
}

class AdminWebAuthnCredentialRecord {
  AdminWebAuthnCredentialRecord({
    required this.id,
    required this.adminUserId,
    required this.credentialIdB64,
    required this.publicKeyCborB64,
    required this.publicKeyAlg,
    required this.signCount,
    required this.createdAt,
    this.transportsJson,
    this.aaguid,
    this.name,
    this.lastUsedAt,
    this.revokedAt,
  });
  final String id;
  final String adminUserId;
  final String credentialIdB64;
  final String publicKeyCborB64;
  final int publicKeyAlg;
  final int signCount;
  final String? transportsJson;
  final String? aaguid;
  final String? name;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  bool get isRevoked => revokedAt != null;
}

class AdminWebAuthnChallengeRecord {
  AdminWebAuthnChallengeRecord({
    required this.id,
    required this.sessionPurpose,
    required this.challengeHash,
    required this.rpId,
    required this.userVerification,
    required this.expiresAt,
    required this.createdAt,
    this.adminUserId,
    this.origin,
    this.usedAt,
    this.metadataJson,
  });
  final String id;
  final String? adminUserId;
  final String sessionPurpose;
  final String challengeHash;
  final String rpId;
  final String? origin;
  final String userVerification;
  final DateTime expiresAt;
  final DateTime? usedAt;
  final DateTime createdAt;
  final String? metadataJson;
}

class AdminPendingLoginRecord {
  AdminPendingLoginRecord({
    required this.id,
    required this.adminUserId,
    required this.expiresAt,
    required this.createdAt,
    this.challengeHash,
    this.usedAt,
  });
  final String id;
  final String adminUserId;
  final String? challengeHash;
  final DateTime expiresAt;
  final DateTime? usedAt;
  final DateTime createdAt;
}

/// SQLite persistence. Ciphertext-only for encryptboxes (no plaintext/PIN/key).
class AppDb {
  AppDb(this.db, {MaybeAdminSecretCipher? adminSecretCipher})
      : adminSecretCipher = adminSecretCipher ?? MaybeAdminSecretCipher(null);
  final Database db;
  final MaybeAdminSecretCipher adminSecretCipher;

  static AppDb open([
    String path = 'cotton_backend.db',
    MaybeAdminSecretCipher? adminSecretCipher,
  ]) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('PRAGMA journal_mode = WAL;');
    db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
    // Registrations waiting for an email code. Only hashes are stored.
    db.execute('''
      CREATE TABLE IF NOT EXISTS pending_registrations (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        code_hash TEXT NOT NULL,
        attempts INTEGER NOT NULL,
        send_count INTEGER NOT NULL,
        last_sent_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_pending_registrations_email ON pending_registrations(email, last_sent_at);');
    db.execute('''
      CREATE TABLE IF NOT EXISTS sessions (
        token_hash TEXT PRIMARY KEY,
        id TEXT,
        user_id TEXT NOT NULL,
        device_id TEXT,
        device_name TEXT,
        created_at TEXT NOT NULL,
        expires_at TEXT,
        last_seen_at TEXT,
        revoked_at TEXT,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');
    // Best-effort migrations for existing local DBs.
    for (final stmt in [
      'ALTER TABLE sessions ADD COLUMN id TEXT',
      'ALTER TABLE sessions ADD COLUMN device_id TEXT',
      'ALTER TABLE sessions ADD COLUMN device_name TEXT',
      'ALTER TABLE sessions ADD COLUMN last_seen_at TEXT',
      'ALTER TABLE sessions ADD COLUMN revoked_at TEXT',
      'ALTER TABLE sessions ADD COLUMN expires_at TEXT',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);');
    db.execute('CREATE INDEX IF NOT EXISTS idx_sessions_id ON sessions(id);');

    db.execute('''
      CREATE TABLE IF NOT EXISTS refresh_tokens (
        token_hash TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        session_id TEXT,
        device_id TEXT,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        revoked_at TEXT,
        replaced_by TEXT,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');
    for (final stmt in [
      'ALTER TABLE refresh_tokens ADD COLUMN session_id TEXT',
      'ALTER TABLE refresh_tokens ADD COLUMN device_id TEXT',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_refresh_user_id ON refresh_tokens(user_id);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_refresh_session_id ON refresh_tokens(session_id);');

    db.execute('''
      CREATE TABLE IF NOT EXISTS encryptboxes (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        algorithm TEXT NOT NULL,
        codecrypt INTEGER,
        cipher_text TEXT NOT NULL,
        nonce TEXT NOT NULL,
        mac TEXT NOT NULL,
        latest_decryption_at TEXT,
        schedule_at TEXT,
        deleted_at TEXT,
        reminder_enabled INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT
      );
    ''');
    for (final stmt in [
      'ALTER TABLE encryptboxes ADD COLUMN updated_at TEXT',
      'ALTER TABLE encryptboxes ADD COLUMN user_id TEXT',
      // E2E key envelope (ciphertext-only). Never stores raw AMK/DEK/secretKey.
      'ALTER TABLE encryptboxes ADD COLUMN key_version INTEGER',
      'ALTER TABLE encryptboxes ADD COLUMN dek_wrap_alg TEXT',
      'ALTER TABLE encryptboxes ADD COLUMN dek_wrap_nonce TEXT',
      'ALTER TABLE encryptboxes ADD COLUMN dek_wrap_cipher_text TEXT',
      'ALTER TABLE encryptboxes ADD COLUMN dek_wrap_mac TEXT',
      // Server arrival time in microseconds; orders delta sync pulls.
      'ALTER TABLE encryptboxes ADD COLUMN received_at INTEGER',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_encryptboxes_user_updated ON encryptboxes(user_id, updated_at);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_encryptboxes_user_received ON encryptboxes(user_id, received_at);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_encryptboxes_received ON encryptboxes(received_at);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_encryptboxes_user_deleted ON encryptboxes(user_id, deleted_at);');
    // Normalize legacy rows so delta sync can see them.
    db.execute(
        "UPDATE encryptboxes SET updated_at = '1970-01-01T00:00:00.000Z' WHERE updated_at IS NULL;");
    _backfillReceivedAt(db);

    // Per-user key bundle for E2E cross-device key envelope.
    // Stores ONLY encrypted AMK + non-secret KDF/algorithm metadata.
    db.execute('''
      CREATE TABLE IF NOT EXISTS user_key_bundles (
        user_id TEXT PRIMARY KEY,
        version INTEGER NOT NULL DEFAULT 1,
        kdf_name TEXT NOT NULL,
        kdf_salt TEXT NOT NULL,
        kdf_params_json TEXT NOT NULL,
        wrap_alg TEXT NOT NULL,
        amk_nonce TEXT NOT NULL,
        amk_cipher_text TEXT NOT NULL,
        amk_mac TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        rotated_at TEXT,
        previous_version INTEGER,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');
    for (final stmt in [
      'ALTER TABLE user_key_bundles ADD COLUMN rotated_at TEXT',
      'ALTER TABLE user_key_bundles ADD COLUMN previous_version INTEGER',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }

    // Profile settings that follow the user to other devices. Encrypted on the
    // device with the account key: the server cannot read them.
    db.execute('''
      CREATE TABLE IF NOT EXISTS user_settings (
        user_id TEXT NOT NULL,
        name TEXT NOT NULL,
        nonce TEXT NOT NULL,
        cipher_text TEXT NOT NULL,
        mac TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        revision INTEGER NOT NULL,
        PRIMARY KEY(user_id, name),
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');

    // End-user account status (admin-managed). Disabled users must not be able
    // to login/refresh/sync. Existing rows default to active (NULL disabled_at).
    for (final stmt in [
      'ALTER TABLE users ADD COLUMN disabled_at TEXT',
      'ALTER TABLE users ADD COLUMN disabled_reason TEXT',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }

    // Admin console schema (separate principals/sessions from end users).
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL,
        created_at TEXT NOT NULL,
        disabled_at TEXT,
        last_login_at TEXT,
        mfa_secret TEXT,
        mfa_enabled_at TEXT,
        mfa_pending_secret TEXT,
        mfa_last_used_step INTEGER
      );
    ''');
    for (final stmt in [
      'ALTER TABLE admin_users ADD COLUMN disabled_at TEXT',
      'ALTER TABLE admin_users ADD COLUMN last_login_at TEXT',
      'ALTER TABLE admin_users ADD COLUMN mfa_secret TEXT',
      'ALTER TABLE admin_users ADD COLUMN mfa_enabled_at TEXT',
      'ALTER TABLE admin_users ADD COLUMN mfa_pending_secret TEXT',
      'ALTER TABLE admin_users ADD COLUMN mfa_last_used_step INTEGER',
      "ALTER TABLE admin_users ADD COLUMN mfa_failed_attempts INTEGER NOT NULL DEFAULT 0",
      'ALTER TABLE admin_users ADD COLUMN mfa_locked_until TEXT',
      // Defaults to 0, so admins from before this column are not affected.
      'ALTER TABLE admin_users ADD COLUMN must_change_password INTEGER NOT NULL DEFAULT 0',
    ]) {
      try {
        db.execute(stmt);
      } catch (_) {}
    }
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_users_username ON admin_users(username);');

    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_sessions (
        token_hash TEXT PRIMARY KEY,
        id TEXT NOT NULL,
        admin_user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        last_seen_at TEXT,
        revoked_at TEXT,
        FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_sessions_admin_user_id ON admin_sessions(admin_user_id);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_sessions_id ON admin_sessions(id);');

    // Append-only by convention (no update/delete helpers). Stores metadata only.
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_audit_log (
        id TEXT PRIMARY KEY,
        actor_admin_id TEXT,
        actor_role TEXT,
        action TEXT NOT NULL,
        target_type TEXT,
        target_id TEXT,
        reason TEXT,
        request_id TEXT,
        ip TEXT,
        outcome TEXT NOT NULL,
        metadata_json TEXT,
        created_at TEXT NOT NULL
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_audit_created_at ON admin_audit_log(created_at DESC);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_audit_actor ON admin_audit_log(actor_admin_id, created_at DESC);');
    // Tamper guard (best-effort): audit log is append-only.
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_update
      BEFORE UPDATE ON admin_audit_log
      BEGIN
        SELECT RAISE(ABORT, 'admin_audit_log is append-only');
      END;
    ''');
    db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_delete
      BEFORE DELETE ON admin_audit_log
      BEGIN
        SELECT RAISE(ABORT, 'admin_audit_log is append-only');
      END;
    ''');

    // Recovery codes for admin MFA (store hashes only; codes shown once).
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_mfa_recovery_codes (
        id TEXT PRIMARY KEY,
        admin_user_id TEXT NOT NULL,
        code_hash TEXT NOT NULL,
        used_at TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_mfa_recovery_admin ON admin_mfa_recovery_codes(admin_user_id);');

    // WebAuthn passkey credentials (admin auth only). Public keys are not secrets
    // but are never exposed in normal API responses.
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_webauthn_credentials (
        id TEXT PRIMARY KEY,
        admin_user_id TEXT NOT NULL,
        credential_id_b64 TEXT NOT NULL UNIQUE,
        public_key_cbor TEXT NOT NULL,
        public_key_alg INTEGER NOT NULL,
        sign_count INTEGER NOT NULL DEFAULT 0,
        transports_json TEXT,
        aaguid TEXT,
        name TEXT,
        created_at TEXT NOT NULL,
        last_used_at TEXT,
        revoked_at TEXT,
        FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_webauthn_cred_user ON admin_webauthn_credentials(admin_user_id, revoked_at, created_at DESC);');

    // Short-lived WebAuthn challenges. Only challenge_hash is stored (no raw).
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_webauthn_challenges (
        id TEXT PRIMARY KEY,
        admin_user_id TEXT,
        session_purpose TEXT NOT NULL,
        challenge_hash TEXT NOT NULL,
        rp_id TEXT NOT NULL,
        origin TEXT,
        user_verification TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        used_at TEXT,
        created_at TEXT NOT NULL,
        metadata_json TEXT
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_webauthn_challenges_expires ON admin_webauthn_challenges(expires_at);');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_webauthn_challenges_user ON admin_webauthn_challenges(admin_user_id, session_purpose, expires_at);');

    // Pending admin login (password verified, passkey step-up pending).
    db.execute('''
      CREATE TABLE IF NOT EXISTS admin_pending_logins (
        id TEXT PRIMARY KEY,
        admin_user_id TEXT NOT NULL,
        challenge_hash TEXT,
        expires_at TEXT NOT NULL,
        used_at TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY(admin_user_id) REFERENCES admin_users(id) ON DELETE CASCADE
      );
    ''');
    db.execute(
        'CREATE INDEX IF NOT EXISTS idx_admin_pending_logins_user ON admin_pending_logins(admin_user_id, expires_at);');

    return AppDb(db, adminSecretCipher: adminSecretCipher);
  }

  /// Stamps rows written before `received_at` existed.
  ///
  /// Cursors used to hold `updated_at` values, so the stamps start after the
  /// newest of those. Every device then pulls these rows once more and gets any
  /// it had missed; rows it already has are ignored by last-write-wins.
  static void _backfillReceivedAt(Database db) {
    final rows = db.select(
        'SELECT id, updated_at FROM encryptboxes WHERE received_at IS NULL ORDER BY updated_at, id');
    if (rows.isEmpty) return;
    var next = _nextReceivedAt(db);
    for (final row in rows) {
      final updatedAt = DateTime.tryParse(row['updated_at'] as String);
      if (updatedAt != null && updatedAt.microsecondsSinceEpoch >= next) {
        next = updatedAt.microsecondsSinceEpoch + 1;
      }
    }
    db.execute('BEGIN');
    try {
      for (final row in rows) {
        db.execute('UPDATE encryptboxes SET received_at = ? WHERE id = ?',
            [next++, row['id']]);
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Now, but always after every earlier stamp, even if the clock steps back.
  static int _nextReceivedAt(Database db) {
    final last = db
        .select('SELECT MAX(received_at) AS last FROM encryptboxes')
        .first['last'] as int?;
    final now = DateTime.now().microsecondsSinceEpoch;
    return last != null && last >= now ? last + 1 : now;
  }

  DateTime? _dt(Object? v) =>
      v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toUtc() : null;

  // --- auth ---
  AuthUserRecord? findUserByUsername(String username) {
    final rows =
        db.select('SELECT * FROM users WHERE username = ? LIMIT 1', [username]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return AuthUserRecord(
      id: row['id'] as String,
      username: row['username'] as String,
      salt: row['salt'] as String,
      passwordHash: row['password_hash'] as String,
      disabledAt: _dt(row['disabled_at']),
      disabledReason: row['disabled_reason'] as String?,
    );
  }

  AuthUserRecord? findUserById(String id) {
    final rows = db.select('SELECT * FROM users WHERE id = ? LIMIT 1', [id]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return AuthUserRecord(
      id: row['id'] as String,
      username: row['username'] as String,
      salt: row['salt'] as String,
      passwordHash: row['password_hash'] as String,
      disabledAt: _dt(row['disabled_at']),
      disabledReason: row['disabled_reason'] as String?,
    );
  }

  void createUser(AuthUserRecord user) {
    db.execute(
      'INSERT INTO users (id, username, salt, password_hash, created_at) VALUES (?, ?, ?, ?, ?)',
      [
        user.id,
        user.username,
        user.salt,
        user.passwordHash,
        DateTime.now().toUtc().toIso8601String()
      ],
    );
  }

  void updateUserPasswordHash(String userId, String passwordHash) {
    db.execute('UPDATE users SET password_hash = ? WHERE id = ?',
        [passwordHash, userId]);
  }

  // --- registrations waiting for an email code ---
  // Times are epoch milliseconds.
  PendingRegistration? pendingRegistration(String id) {
    final rows =
        db.select('SELECT * FROM pending_registrations WHERE id = ?', [id]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    DateTime time(String col) =>
        DateTime.fromMillisecondsSinceEpoch(row[col] as int, isUtc: true);
    return PendingRegistration(
      id: row['id'] as String,
      email: row['email'] as String,
      passwordHash: row['password_hash'] as String,
      codeHash: row['code_hash'] as String,
      attempts: row['attempts'] as int,
      sendCount: row['send_count'] as int,
      lastSentAt: time('last_sent_at'),
      expiresAt: time('expires_at'),
    );
  }

  void savePendingRegistration(PendingRegistration p) => db.execute(
        '''INSERT OR REPLACE INTO pending_registrations
           (id, email, password_hash, code_hash, attempts, send_count, last_sent_at, expires_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          p.id,
          p.email,
          p.passwordHash,
          p.codeHash,
          p.attempts,
          p.sendCount,
          p.lastSentAt.millisecondsSinceEpoch,
          p.expiresAt.millisecondsSinceEpoch,
        ],
      );

  void countPendingRegistrationAttempt(String id) => db.execute(
      'UPDATE pending_registrations SET attempts = attempts + 1 WHERE id = ?',
      [id]);

  void deletePendingRegistration(String id) =>
      db.execute('DELETE FROM pending_registrations WHERE id = ?', [id]);

  void deletePendingRegistrationsFor(String email) =>
      db.execute('DELETE FROM pending_registrations WHERE email = ?', [email]);

  void deletePendingRegistrationsBefore(DateTime time) => db.execute(
      'DELETE FROM pending_registrations WHERE last_sent_at < ?',
      [time.millisecondsSinceEpoch]);

  /// Names a pending registration in the admin console. The real id is a secret
  /// that completes the registration together with the code.
  static String _pendingRegistrationAdminId(String id) =>
      hashToken('admin-registration:$id');

  ({List<Map<String, dynamic>> items, int total})
      listPendingRegistrationsForAdmin({
    String? query,
    int limit = 50,
    int offset = 0,
  }) {
    final q = query?.trim().toLowerCase() ?? '';
    final where = q.isEmpty ? '' : r"WHERE lower(email) LIKE ? ESCAPE '\'";
    final args = <Object?>[if (q.isNotEmpty) '%${_escapeLike(q)}%'];
    final total = db.select(
        'SELECT COUNT(*) AS c FROM pending_registrations $where',
        args).first['c'] as int;
    final rows = db.select(
      '''SELECT id, email, attempts, send_count, last_sent_at, expires_at
         FROM pending_registrations $where
         ORDER BY last_sent_at DESC, id LIMIT ? OFFSET ?''',
      [...args, limit, offset],
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    String time(Object? millis) =>
        DateTime.fromMillisecondsSinceEpoch(millis as int, isUtc: true)
            .toIso8601String();
    return (
      items: [
        for (final row in rows)
          <String, dynamic>{
            'id': _pendingRegistrationAdminId(row['id'] as String),
            'email': row['email'],
            'status': (row['expires_at'] as int) <= now
                ? 'expired'
                : (row['attempts'] as int) >= EmailVerification.maxAttempts
                    ? 'locked'
                    : 'waiting',
            'attempts': row['attempts'],
            'max_attempts': EmailVerification.maxAttempts,
            'send_count': row['send_count'],
            'last_sent_at': time(row['last_sent_at']),
            'expires_at': time(row['expires_at']),
          },
      ],
      total: total,
    );
  }

  /// Returns the email address, or null when no registration has this [adminId].
  String? cancelPendingRegistration(String adminId) {
    for (final row in db.select('SELECT id, email FROM pending_registrations')) {
      final id = row['id'] as String;
      if (_pendingRegistrationAdminId(id) != adminId) continue;
      deletePendingRegistration(id);
      return row['email'] as String;
    }
    return null;
  }

  /// Codes sent to [email], across every registration for it.
  ({int count, DateTime? lastSentAt}) recentVerificationSends(String email,
      {required DateTime since}) {
    final row = db.select(
      '''SELECT COALESCE(SUM(send_count), 0) AS count, MAX(last_sent_at) AS last
         FROM pending_registrations WHERE email = ? AND last_sent_at > ?''',
      [email, since.millisecondsSinceEpoch],
    ).first;
    final last = row['last'] as int?;
    return (
      count: row['count'] as int,
      lastSentAt: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
    );
  }

  // --- sessions (access tokens) ---
  void createSession({
    required String sessionId,
    required String tokenHash,
    required String userId,
    Duration ttl = const Duration(minutes: 15),
    String? deviceId,
    String? deviceName,
  }) {
    final now = DateTime.now().toUtc();
    db.execute(
      '''INSERT INTO sessions
         (token_hash, id, user_id, device_id, device_name, created_at, expires_at, last_seen_at, revoked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL)''',
      [
        tokenHash,
        sessionId,
        userId,
        deviceId,
        deviceName,
        now.toIso8601String(),
        now.add(ttl).toIso8601String(),
        now.toIso8601String(),
      ],
    );
  }

  SessionRecord? sessionForTokenHash(String tokenHash) {
    final rows = db.select(
        'SELECT * FROM sessions WHERE token_hash = ? LIMIT 1', [tokenHash]);
    if (rows.isEmpty) return null;
    final s = _rowToSession(rows.first);
    if (!s.isActive) {
      // Opportunistic cleanup for expired access tokens only; keep revoked for audit/debug.
      if (s.isExpired && !s.isRevoked) {
        deleteSessionByTokenHash(tokenHash);
      }
      return null;
    }
    // Touch last_seen_at (best-effort; cheap).
    try {
      db.execute('UPDATE sessions SET last_seen_at = ? WHERE token_hash = ?',
          [DateTime.now().toUtc().toIso8601String(), tokenHash]);
    } catch (_) {}
    return s;
  }

  /// Back-compat helper.
  String? userIdForTokenHash(String tokenHash) =>
      sessionForTokenHash(tokenHash)?.userId;

  SessionRecord? findSessionById(String sessionId, {required String userId}) {
    final rows = db.select(
        'SELECT * FROM sessions WHERE id = ? AND user_id = ? LIMIT 1',
        [sessionId, userId]);
    if (rows.isEmpty) return null;
    return _rowToSession(rows.first);
  }

  List<SessionRecord> listSessionsForUser(String userId) {
    final rows = db.select(
        'SELECT * FROM sessions WHERE user_id = ? ORDER BY created_at DESC',
        [userId]);
    final byId = <String, SessionRecord>{};
    for (final row in rows) {
      final s = _rowToSession(row);
      final existing = byId[s.id];
      if (existing == null) {
        byId[s.id] = s;
        continue;
      }
      // Keep the most relevant record for a logical session id:
      // prefer active over revoked/expired, then most recently seen/created.
      final existingScore = (existing.isActive ? 1 : 0);
      final newScore = (s.isActive ? 1 : 0);
      final existingSeen = existing.lastSeenAt ?? existing.createdAt;
      final newSeen = s.lastSeenAt ?? s.createdAt;
      if (newScore > existingScore ||
          (newScore == existingScore && newSeen.isAfter(existingSeen))) {
        byId[s.id] = s;
      }
    }
    final list = byId.values.toList();
    list.sort((a, b) {
      final as = a.lastSeenAt ?? a.createdAt;
      final bs = b.lastSeenAt ?? b.createdAt;
      return bs.compareTo(as);
    });
    return list;
  }

  void deleteSessionByTokenHash(String tokenHash) {
    db.execute('DELETE FROM sessions WHERE token_hash = ?', [tokenHash]);
  }

  void revokeSessionById(String sessionId, {required String userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
        'UPDATE sessions SET revoked_at = ? WHERE id = ? AND user_id = ? AND revoked_at IS NULL',
        [now, sessionId, userId]);
    db.execute(
        'UPDATE refresh_tokens SET revoked_at = ? WHERE session_id = ? AND user_id = ? AND revoked_at IS NULL',
        [now, sessionId, userId]);
  }

  void revokeAllSessionsForUser(String userId) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
        'UPDATE sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL',
        [now, userId]);
    db.execute(
        'UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL',
        [now, userId]);
  }

  SessionRecord _rowToSession(Row row) {
    DateTime? dt(Object? v) =>
        v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
    return SessionRecord(
      id: (row['id'] as String?) ?? (row['token_hash'] as String),
      tokenHash: row['token_hash'] as String,
      userId: row['user_id'] as String,
      deviceId: row['device_id'] as String?,
      deviceName: row['device_name'] as String?,
      createdAt: dt(row['created_at']) ?? DateTime.now().toUtc(),
      expiresAt: dt(row['expires_at']) ??
          DateTime.now().toUtc().add(const Duration(minutes: 15)),
      lastSeenAt: dt(row['last_seen_at']),
      revokedAt: dt(row['revoked_at']),
    );
  }

  // --- refresh tokens ---
  void createRefreshToken({
    required String tokenHash,
    required String userId,
    required String sessionId,
    Duration ttl = const Duration(days: 30),
    String? deviceId,
  }) {
    final now = DateTime.now().toUtc();
    db.execute(
      '''INSERT INTO refresh_tokens
         (token_hash, user_id, session_id, device_id, created_at, expires_at, revoked_at, replaced_by)
         VALUES (?, ?, ?, ?, ?, ?, NULL, NULL)''',
      [
        tokenHash,
        userId,
        sessionId,
        deviceId,
        now.toIso8601String(),
        now.add(ttl).toIso8601String(),
      ],
    );
  }

  RefreshTokenRecord? refreshTokenByHash(String tokenHash) {
    final rows = db.select(
        'SELECT * FROM refresh_tokens WHERE token_hash = ? LIMIT 1',
        [tokenHash]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    DateTime? dt(Object? v) =>
        v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
    return RefreshTokenRecord(
      tokenHash: row['token_hash'] as String,
      userId: row['user_id'] as String,
      sessionId: row['session_id'] as String?,
      deviceId: row['device_id'] as String?,
      expiresAt:
          dt(row['expires_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      revokedAt: dt(row['revoked_at']),
      replacedBy: row['replaced_by'] as String?,
    );
  }

  String? userIdForRefreshTokenHash(String tokenHash) {
    final rec = refreshTokenByHash(tokenHash);
    if (rec == null) return null;
    if (rec.revokedAt != null) return null;
    if (rec.expiresAt.isBefore(DateTime.now().toUtc())) return null;
    return rec.userId;
  }

  void revokeRefreshToken(String tokenHash, {String? replacedBy}) {
    db.execute(
        'UPDATE refresh_tokens SET revoked_at = ?, replaced_by = ? WHERE token_hash = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), replacedBy, tokenHash]);
  }

  void revokeRefreshTokensForSession(String sessionId,
      {required String userId}) {
    db.execute(
        'UPDATE refresh_tokens SET revoked_at = ? WHERE session_id = ? AND user_id = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), sessionId, userId]);
  }

  void revokeAllUserRefreshTokens(String userId) {
    db.execute(
        'UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), userId]);
  }

  // --- end-user admin state / support actions ---
  void disableUser(String userId, {String? reason}) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      'UPDATE users SET disabled_at = ?, disabled_reason = ? WHERE id = ?',
      [now, reason, userId],
    );
    // Safety: revoke active sessions/refresh tokens so existing access stops.
    revokeAllSessionsForUser(userId);
  }

  void enableUser(String userId) {
    db.execute(
      'UPDATE users SET disabled_at = NULL, disabled_reason = NULL WHERE id = ?',
      [userId],
    );
  }

  static String _escapeLike(String text) =>
      text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');

  ({String sql, List<Object?> args}) _usersFilter(
      String? query, bool? disabled) {
    final q = query?.trim().toLowerCase() ?? '';
    final where = [
      if (q.isNotEmpty) r"(u.id = ? OR lower(u.username) LIKE ? ESCAPE '\')",
      if (disabled != null)
        'u.disabled_at IS ${disabled ? 'NOT NULL' : 'NULL'}',
    ];
    return (
      sql: where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}',
      args: [
        if (q.isNotEmpty) ...[q, '${_escapeLike(q)}%'],
      ],
    );
  }

  /// Users that [listUsersForAdmin] finds with the same filter.
  int countUsersForAdmin({String? query, bool? disabled}) {
    final filter = _usersFilter(query, disabled);
    return db
        .select('SELECT COUNT(*) AS c FROM users u ${filter.sql}', filter.args)
        .first['c'] as int;
  }

  List<Map<String, dynamic>> listUsersForAdmin({
    String? query,
    bool? disabled,
    int limit = 50,
    int offset = 0,
  }) {
    final filter = _usersFilter(query, disabled);
    final rows = db.select('''
      SELECT
        u.id,
        u.username,
        u.created_at,
        u.disabled_at,
        u.disabled_reason,
        (SELECT COUNT(*) FROM sessions s WHERE s.user_id = u.id AND s.revoked_at IS NULL AND s.expires_at > ?) AS active_session_count,
        (SELECT COUNT(*) FROM sessions s WHERE s.user_id = u.id) AS session_count,
        (SELECT COUNT(*) FROM encryptboxes e WHERE e.user_id = u.id) AS encryptbox_count,
        (SELECT COUNT(*) FROM encryptboxes e WHERE e.user_id = u.id AND e.deleted_at IS NOT NULL) AS deleted_encryptbox_count,
        (SELECT MAX(s.last_seen_at) FROM sessions s WHERE s.user_id = u.id) AS last_seen_at,
        (SELECT MAX(e.received_at) FROM encryptboxes e WHERE e.user_id = u.id) AS last_sync_received_at,
        (SELECT version FROM user_key_bundles kb WHERE kb.user_id = u.id LIMIT 1) AS key_bundle_version,
        (SELECT updated_at FROM user_key_bundles kb WHERE kb.user_id = u.id LIMIT 1) AS key_bundle_updated_at
      FROM users u
      ${filter.sql}
      ORDER BY u.created_at DESC, u.id
      LIMIT ? OFFSET ?
    ''', [
      DateTime.now().toUtc().toIso8601String(),
      ...filter.args,
      limit,
      offset,
    ]);

    return rows.map((row) {
      final lastSyncMicros = row['last_sync_received_at'];
      String? lastSyncAt;
      if (lastSyncMicros is int) {
        lastSyncAt = DateTime.fromMicrosecondsSinceEpoch(lastSyncMicros,
                isUtc: true)
            .toIso8601String();
      }
      return <String, dynamic>{
        'id': row['id'],
        'username': row['username'],
        'createdAt': row['created_at'],
        'disabledAt': row['disabled_at'],
        'disabledReason': row['disabled_reason'],
        'activeSessionCount': row['active_session_count'] ?? 0,
        'sessionCount': row['session_count'] ?? 0,
        'encryptboxCount': row['encryptbox_count'] ?? 0,
        'deletedEncryptboxCount': row['deleted_encryptbox_count'] ?? 0,
        'lastSeenAt': row['last_seen_at'],
        'lastSyncReceivedAt': lastSyncAt,
        'hasKeyBundle': row['key_bundle_version'] != null,
        'keyBundleVersion': row['key_bundle_version'],
        'keyBundleUpdatedAt': row['key_bundle_updated_at'],
      };
    }).toList();
  }

  Map<String, dynamic>? getUserForAdmin(String userId) {
    final rows = listUsersForAdmin(query: userId, limit: 50, offset: 0);
    for (final row in rows) {
      if (row['id'] == userId) return row;
    }
    // Fallback direct lookup (in case query behavior not matching exact id)
    final direct = db.select('SELECT * FROM users WHERE id = ? LIMIT 1', [userId]);
    if (direct.isEmpty) return null;
    final row = direct.first;
    final lastSync = db.select(
        'SELECT MAX(received_at) AS v FROM encryptboxes WHERE user_id = ?',
        [userId]).first['v'];
    String? lastSyncAt;
    if (lastSync is int) {
      lastSyncAt =
          DateTime.fromMicrosecondsSinceEpoch(lastSync, isUtc: true)
              .toIso8601String();
    }
    final kb = getKeyBundle(userId);
    final activeSessions = db.select(
        'SELECT COUNT(*) AS c FROM sessions WHERE user_id = ? AND revoked_at IS NULL AND expires_at > ?',
        [userId, DateTime.now().toUtc().toIso8601String()]).first['c'] as int? ?? 0;
    final sessionCount = db.select(
        'SELECT COUNT(*) AS c FROM sessions WHERE user_id = ?',
        [userId]).first['c'] as int? ?? 0;
    final encCount = db.select(
        'SELECT COUNT(*) AS c FROM encryptboxes WHERE user_id = ?',
        [userId]).first['c'] as int? ?? 0;
    final delCount = db.select(
        'SELECT COUNT(*) AS c FROM encryptboxes WHERE user_id = ? AND deleted_at IS NOT NULL',
        [userId]).first['c'] as int? ?? 0;
    final lastSeen = db.select(
        'SELECT MAX(last_seen_at) AS v FROM sessions WHERE user_id = ?',
        [userId]).first['v'];
    return <String, dynamic>{
      'id': row['id'],
      'username': row['username'],
      'createdAt': row['created_at'],
      'disabledAt': row['disabled_at'],
      'disabledReason': row['disabled_reason'],
      'activeSessionCount': activeSessions,
      'sessionCount': sessionCount,
      'encryptboxCount': encCount,
      'deletedEncryptboxCount': delCount,
      'lastSeenAt': lastSeen,
      'lastSyncReceivedAt': lastSyncAt,
      'hasKeyBundle': kb != null,
      'keyBundleVersion': kb?.version,
      'keyBundleUpdatedAt': kb?.updatedAt.toUtc().toIso8601String(),
    };
  }

  List<Map<String, dynamic>> listUserSessionsForAdmin(String userId) {
    final rows = db.select(
      '''SELECT id, user_id, device_id, device_name, created_at, expires_at, last_seen_at, revoked_at
         FROM sessions WHERE user_id = ? ORDER BY created_at DESC''',
      [userId],
    );
    // Deduplicate by logical session id, preferring active/latest.
    final byId = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final createdAt = _dt(row['created_at']);
      final expiresAt = _dt(row['expires_at']);
      final lastSeenAt = _dt(row['last_seen_at']);
      final revokedAt = _dt(row['revoked_at']);
      final isRevoked = revokedAt != null;
      final isExpired = expiresAt != null && expiresAt.isBefore(DateTime.now().toUtc());
      final map = <String, dynamic>{
        'id': row['id'],
        'deviceId': row['device_id'],
        'deviceName': row['device_name'],
        'createdAt': createdAt?.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
        'lastSeenAt': lastSeenAt?.toIso8601String(),
        'revokedAt': revokedAt?.toIso8601String(),
        'isActive': !isRevoked && !isExpired,
      };
      final id = map['id'] as String? ?? '';
      final existing = byId[id];
      if (existing == null) {
        byId[id] = map;
      } else {
        final existingActive = existing['isActive'] == true ? 1 : 0;
        final newActive = map['isActive'] == true ? 1 : 0;
        final existingSeen = DateTime.tryParse((existing['lastSeenAt'] ?? existing['createdAt'] ?? '') as String) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final newSeen = DateTime.tryParse((map['lastSeenAt'] ?? map['createdAt'] ?? '') as String) ?? DateTime.fromMillisecondsSinceEpoch(0);
        if (newActive > existingActive || (newActive == existingActive && newSeen.isAfter(existingSeen))) {
          byId[id] = map;
        }
      }
    }
    final list = byId.values.toList();
    list.sort((a, b) {
      final as = DateTime.tryParse((a['lastSeenAt'] ?? a['createdAt'] ?? '') as String) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bs = DateTime.tryParse((b['lastSeenAt'] ?? b['createdAt'] ?? '') as String) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bs.compareTo(as);
    });
    return list;
  }

  // --- admin users / sessions / audit (separate from end users) ---
  AdminUserRecord? findAdminUserByUsername(String username) {
    final rows = db.select(
        'SELECT * FROM admin_users WHERE username = ? LIMIT 1', [username]);
    if (rows.isEmpty) return null;
    return _rowToAdminUser(rows.first);
  }

  AdminUserRecord? findAdminUserById(String id) {
    final rows =
        db.select('SELECT * FROM admin_users WHERE id = ? LIMIT 1', [id]);
    if (rows.isEmpty) return null;
    return _rowToAdminUser(rows.first);
  }

  bool hasAdminOwner() => db
      .select("SELECT 1 FROM admin_users WHERE role = 'owner' LIMIT 1")
      .isNotEmpty;

  void createAdminUser({
    required String id,
    required String username,
    required String passwordHash,
    required String role,
    bool mustChangePassword = false,
  }) {
    db.execute(
      '''INSERT INTO admin_users (id, username, password_hash, role, created_at, disabled_at, last_login_at, must_change_password)
         VALUES (?, ?, ?, ?, ?, NULL, NULL, ?)''',
      [
        id,
        username,
        passwordHash,
        role,
        DateTime.now().toUtc().toIso8601String(),
        mustChangePassword ? 1 : 0,
      ],
    );
  }

  void updateAdminLastLogin(String adminUserId) {
    db.execute('UPDATE admin_users SET last_login_at = ? WHERE id = ?',
        [DateTime.now().toUtc().toIso8601String(), adminUserId]);
  }

  // Admin TOTP secrets are encrypted at rest when ADMIN_MFA_ENCRYPTION_KEY is
  // configured (AES-256-GCM, v1:... payload). When no key is configured (dev),
  // secrets are stored as legacy plaintext for backward compatibility.
  // Decryption is fail-safe: encrypted values with missing/wrong key decrypt to
  // '' (non-null) so MFA verification fails closed. Never log or expose secrets.
  Future<void> setAdminMfaPendingSecret(
      String adminUserId, String secretBase32) async {
    final stored = await adminSecretCipher.encryptForStore(secretBase32);
    db.execute(
      'UPDATE admin_users SET mfa_pending_secret = ? WHERE id = ?',
      [stored, adminUserId],
    );
  }

  /// Decrypts an admin MFA secret read from storage (transparent to callers).
  /// Returns null for missing values. Returns '' for undecryptable encrypted
  /// values (fail-safe: verification fails closed).
  Future<String?> decryptAdminMfaSecret(String? stored) {
    return adminSecretCipher.decryptFromStore(stored);
  }

  /// Decrypts an admin MFA secret and, when it was encrypted with a previous
  /// (fallback) key, opportunistically re-encrypts it with the current key.
  ///
  /// This completes key rotation lazily on successful use without changing
  /// behavior. Rewrap is best-effort and never logs secret material.
  Future<String?> decryptAdminMfaSecretForUser(
    String adminUserId,
    String? stored, {
    required String field,
  }) async {
    if (stored == null) return null;
    final result = await adminSecretCipher.decryptFromStoreDetailed(stored);
    if (result == null) return null;
    if (result.usedFallbackKey &&
        result.value != null &&
        result.value!.isNotEmpty &&
        (field == 'mfa_secret' || field == 'mfa_pending_secret')) {
      try {
        final rewrapped = await adminSecretCipher.encryptForStore(result.value);
        if (rewrapped != null && rewrapped != stored) {
          // Optimistic guard: only update if the stored value is unchanged.
          db.execute(
            'UPDATE admin_users SET $field = ? WHERE id = ? AND $field = ?',
            [rewrapped, adminUserId, stored],
          );
        }
      } catch (_) {
        // Best-effort: decryption already succeeded; do not block auth.
      }
    }
    return result.value;
  }

  /// Promotes pending MFA secret to active. Caller must verify code first.
  void confirmAdminMfa(String adminUserId) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      '''UPDATE admin_users
         SET mfa_secret = mfa_pending_secret,
             mfa_enabled_at = ?,
             mfa_pending_secret = NULL
         WHERE id = ? AND mfa_pending_secret IS NOT NULL''',
      [now, adminUserId],
    );
  }

  void disableAdminMfa(String adminUserId) {
    db.execute(
      '''UPDATE admin_users
         SET mfa_secret = NULL,
             mfa_enabled_at = NULL,
             mfa_pending_secret = NULL,
             mfa_last_used_step = NULL
         WHERE id = ?''',
      [adminUserId],
    );
    // Recovery codes are useless once MFA is disabled; remove them.
    db.execute('DELETE FROM admin_mfa_recovery_codes WHERE admin_user_id = ?',
        [adminUserId]);
  }

  /// Atomically marks a TOTP step as used. Returns false when the step was
  /// already used (replay) or is not newer than the last used step.
  bool tryMarkAdminTotpStepUsed(String adminUserId, int step) {
    db.execute(
      '''UPDATE admin_users
         SET mfa_last_used_step = ?
         WHERE id = ? AND (mfa_last_used_step IS NULL OR mfa_last_used_step < ?)''',
      [step, adminUserId, step],
    );
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  void replaceAdminRecoveryCodes(String adminUserId, List<String> codeHashes) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute('BEGIN');
    try {
      db.execute(
          'DELETE FROM admin_mfa_recovery_codes WHERE admin_user_id = ?',
          [adminUserId]);
      for (var i = 0; i < codeHashes.length; i++) {
        final id = '${adminUserId}_${now}_$i';
        db.execute(
          '''INSERT INTO admin_mfa_recovery_codes (id, admin_user_id, code_hash, used_at, created_at)
             VALUES (?, ?, ?, NULL, ?)''',
          [id, adminUserId, codeHashes[i], now],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Consumes an unused recovery code. Returns true if a code was consumed.
  bool consumeAdminRecoveryCode(String adminUserId, String codeHash) {
    // Find an unused matching code.
    final rows = db.select(
      '''SELECT id FROM admin_mfa_recovery_codes
         WHERE admin_user_id = ? AND code_hash = ? AND used_at IS NULL
         LIMIT 1''',
      [adminUserId, codeHash],
    );
    if (rows.isEmpty) return false;
    final id = rows.first['id'] as String;
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      '''UPDATE admin_mfa_recovery_codes SET used_at = ?
         WHERE id = ? AND used_at IS NULL''',
      [now, id],
    );
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  int countUnusedAdminRecoveryCodes(String adminUserId) {
    final row = db.select(
      '''SELECT COUNT(*) AS c FROM admin_mfa_recovery_codes
         WHERE admin_user_id = ? AND used_at IS NULL''',
      [adminUserId],
    ).first;
    return (row['c'] as int?) ?? 0;
  }

  /// Records a failed MFA verification attempt and applies lockout when the
  /// threshold is reached. Never exposes counts to callers/responses.
  void recordAdminMfaFailure(
    String adminUserId, {
    required int maxAttempts,
    required Duration lockDuration,
  }) {
    final now = DateTime.now().toUtc();
    final row = db.select(
      'SELECT mfa_failed_attempts FROM admin_users WHERE id = ? LIMIT 1',
      [adminUserId],
    );
    if (row.isEmpty) return;
    final current = (row.first['mfa_failed_attempts'] as int?) ?? 0;
    final next = current + 1;
    if (next >= maxAttempts) {
      db.execute(
        '''UPDATE admin_users
           SET mfa_failed_attempts = 0, mfa_locked_until = ?
           WHERE id = ?''',
        [now.add(lockDuration).toIso8601String(), adminUserId],
      );
    } else {
      db.execute(
        'UPDATE admin_users SET mfa_failed_attempts = ? WHERE id = ?',
        [next, adminUserId],
      );
    }
  }

  /// Clears MFA failure counter/lockout after a successful verification.
  void clearAdminMfaFailures(String adminUserId) {
    db.execute(
      '''UPDATE admin_users
         SET mfa_failed_attempts = 0, mfa_locked_until = NULL
         WHERE id = ?''',
      [adminUserId],
    );
  }

  /// Owner-only admin MFA reset target: clears MFA secrets/state, recovery
  /// codes, and lockout counters. Session revocation is handled by caller
  /// (so caller can decide audit ordering) but we also provide a convenience.
  void resetAdminMfaState(String adminUserId) {
    db.execute(
      '''UPDATE admin_users
         SET mfa_secret = NULL,
             mfa_enabled_at = NULL,
             mfa_pending_secret = NULL,
             mfa_last_used_step = NULL,
             mfa_failed_attempts = 0,
             mfa_locked_until = NULL
         WHERE id = ?''',
      [adminUserId],
    );
    db.execute('DELETE FROM admin_mfa_recovery_codes WHERE admin_user_id = ?',
        [adminUserId]);
  }

  List<Map<String, dynamic>> listAdminUsersForAdmin() {
    final rows = db.select('''
      SELECT id, username, role, created_at, disabled_at, last_login_at, mfa_secret, mfa_enabled_at
      FROM admin_users
      ORDER BY created_at DESC, id ASC
    ''');
    return rows.map((row) {
      final mfaSecret = row['mfa_secret'];
      final mfaEnabledAt = row['mfa_enabled_at'];
      final mfaEnabled = mfaSecret is String &&
          mfaSecret.isNotEmpty &&
          mfaEnabledAt is String &&
          mfaEnabledAt.isNotEmpty;
      return <String, dynamic>{
        'id': row['id'],
        'username': row['username'],
        'role': row['role'],
        'createdAt': row['created_at'],
        'disabledAt': row['disabled_at'],
        'lastLoginAt': row['last_login_at'],
        'mfa_enabled': mfaEnabled,
        // No secrets/counters/lock state.
      };
    }).toList();
  }

  int countActiveOwners() {
    final row = db.select(
        "SELECT COUNT(*) AS c FROM admin_users WHERE role = 'owner' AND disabled_at IS NULL")
        .first;
    return (row['c'] as int?) ?? 0;
  }

  Map<String, int> getAdminConsoleCounts() {
    int scalar(String sql, [List<Object?> args = const []]) {
      final row = db.select(sql, args).first;
      final v = row['c'];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return 0;
    }

    final now = DateTime.now().toUtc().toIso8601String();
    return <String, int>{
      'adminUsers': scalar('SELECT COUNT(*) AS c FROM admin_users'),
      'adminUsersDisabled':
          scalar('SELECT COUNT(*) AS c FROM admin_users WHERE disabled_at IS NOT NULL'),
      'endUsers': scalar('SELECT COUNT(*) AS c FROM users'),
      'endUsersDisabled':
          scalar('SELECT COUNT(*) AS c FROM users WHERE disabled_at IS NOT NULL'),
      'activeEndUserSessions': scalar(
        'SELECT COUNT(*) AS c FROM sessions WHERE revoked_at IS NULL AND expires_at > ?',
        [now],
      ),
      'activeAdminSessions': scalar(
        'SELECT COUNT(*) AS c FROM admin_sessions WHERE revoked_at IS NULL AND expires_at > ?',
        [now],
      ),
    };
  }

  /// Aggregates for the console's first page. Counts and times only.
  Map<String, dynamic> getAdminOverview(DateTime now) {
    Object? value(String sql, [List<Object?> args = const []]) =>
        db.select('SELECT ($sql) AS v', args).first['v'];
    String ago(Duration time) => now.subtract(time).toIso8601String();

    final today = DateTime.utc(now.year, now.month, now.day);
    final days = [
      for (var i = 13; i >= 0; i--)
        DateTime.utc(today.year, today.month, today.day - i)
            .toIso8601String()
            .substring(0, 10),
    ];
    final signups = {
      for (final row in db.select(
        '''SELECT substr(created_at, 1, 10) AS day, COUNT(*) AS c
           FROM users WHERE created_at >= ? GROUP BY day''',
        [days.first],
      ))
        row['day']: row['c'],
    };
    final lastReceived =
        value('SELECT MAX(received_at) FROM encryptboxes') as int?;
    return {
      'users': {
        'total': value('SELECT COUNT(*) FROM users'),
        'disabled':
            value('SELECT COUNT(*) FROM users WHERE disabled_at IS NOT NULL'),
        'new_24h': value('SELECT COUNT(*) FROM users WHERE created_at >= ?',
            [ago(const Duration(hours: 24))]),
        'new_7d': value('SELECT COUNT(*) FROM users WHERE created_at >= ?',
            [ago(const Duration(days: 7))]),
      },
      'signups_by_day': [
        for (final day in days) {'date': day, 'count': signups[day] ?? 0},
      ],
      'registrations': {
        'pending': value(
            'SELECT COUNT(*) FROM pending_registrations WHERE expires_at > ?',
            [now.millisecondsSinceEpoch]),
        'expired': value(
            'SELECT COUNT(*) FROM pending_registrations WHERE expires_at <= ?',
            [now.millisecondsSinceEpoch]),
      },
      'sessions': {
        // A refreshed session has one row per access token.
        'active': value(
            'SELECT COUNT(DISTINCT id) FROM sessions WHERE revoked_at IS NULL AND expires_at > ?',
            [now.toIso8601String()]),
      },
      'sync': {
        'notes_total':
            value('SELECT COUNT(*) FROM encryptboxes WHERE deleted_at IS NULL'),
        'last_received_at': lastReceived == null
            ? null
            : DateTime.fromMicrosecondsSinceEpoch(lastReceived, isUtc: true)
                .toIso8601String(),
      },
      'security': {
        'admins_total':
            value('SELECT COUNT(*) FROM admin_users WHERE disabled_at IS NULL'),
        'admins_without_mfa': value(
            '''SELECT COUNT(*) FROM admin_users WHERE disabled_at IS NULL
               AND (mfa_secret IS NULL OR mfa_enabled_at IS NULL)'''),
        'admin_login_failures_24h': value(
            '''SELECT COUNT(*) FROM admin_audit_log WHERE created_at >= ?
               AND action IN ('admin.login.failure', 'admin.passkey.login.failure',
                              'admin.passkey.login_options.failure')''',
            [ago(const Duration(hours: 24))]),
      },
      'storage': {
        'db_bytes': value(
            'SELECT page_count * page_size FROM pragma_page_count(), pragma_page_size()'),
      },
    };
  }

  void setAdminUserDisabled(String adminUserId, {required bool disabled}) {
    if (disabled) {
      db.execute(
        'UPDATE admin_users SET disabled_at = ? WHERE id = ? AND disabled_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), adminUserId],
      );
    } else {
      db.execute(
        'UPDATE admin_users SET disabled_at = NULL WHERE id = ?',
        [adminUserId],
      );
    }
  }

  void updateAdminUserRole(String adminUserId, String role) {
    db.execute(
        'UPDATE admin_users SET role = ? WHERE id = ?', [role, adminUserId]);
  }

  void updateAdminUserPasswordHash(String adminUserId, String passwordHash,
      {required bool mustChangePassword}) {
    db.execute(
        'UPDATE admin_users SET password_hash = ?, must_change_password = ? WHERE id = ?',
        [passwordHash, mustChangePassword ? 1 : 0, adminUserId]);
  }

  List<Map<String, dynamic>> listAdminSessionsForAdminUser(String adminUserId) {
    final rows = db.select(
      '''SELECT id, admin_user_id, created_at, expires_at, last_seen_at, revoked_at
         FROM admin_sessions
         WHERE admin_user_id = ?
         ORDER BY created_at DESC''',
      [adminUserId],
    );
    final byId = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final createdAt = _dt(row['created_at']);
      final expiresAt = _dt(row['expires_at']);
      final lastSeenAt = _dt(row['last_seen_at']);
      final revokedAt = _dt(row['revoked_at']);
      final isRevoked = revokedAt != null;
      final isExpired =
          expiresAt != null && expiresAt.isBefore(DateTime.now().toUtc());
      final map = <String, dynamic>{
        'id': row['id'],
        'adminUserId': row['admin_user_id'],
        'createdAt': createdAt?.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
        'lastSeenAt': lastSeenAt?.toIso8601String(),
        'revokedAt': revokedAt?.toIso8601String(),
        'isActive': !isRevoked && !isExpired,
      };
      final id = (map['id'] as String?) ?? '';
      final existing = byId[id];
      if (existing == null) {
        byId[id] = map;
      } else {
        final existingActive = existing['isActive'] == true ? 1 : 0;
        final newActive = map['isActive'] == true ? 1 : 0;
        final existingSeen = DateTime.tryParse(
                (existing['lastSeenAt'] ?? existing['createdAt'] ?? '')
                    as String) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final newSeen = DateTime.tryParse(
                (map['lastSeenAt'] ?? map['createdAt'] ?? '') as String) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        if (newActive > existingActive ||
            (newActive == existingActive && newSeen.isAfter(existingSeen))) {
          byId[id] = map;
        }
      }
    }
    final list = byId.values.toList();
    list.sort((a, b) {
      final as = DateTime.tryParse(
              (a['lastSeenAt'] ?? a['createdAt'] ?? '') as String) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final bs = DateTime.tryParse(
              (b['lastSeenAt'] ?? b['createdAt'] ?? '') as String) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return bs.compareTo(as);
    });
    return list;
  }

  bool revokeAdminSessionById(String sessionId,
      {required String adminUserId}) {
    db.execute(
      '''UPDATE admin_sessions SET revoked_at = ?
         WHERE id = ? AND admin_user_id = ? AND revoked_at IS NULL''',
      [DateTime.now().toUtc().toIso8601String(), sessionId, adminUserId],
    );
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  void createAdminSession({
    required String sessionId,
    required String tokenHash,
    required String adminUserId,
    required Duration ttl,
  }) {
    final now = DateTime.now().toUtc();
    db.execute(
      '''INSERT INTO admin_sessions
         (token_hash, id, admin_user_id, created_at, expires_at, last_seen_at, revoked_at)
         VALUES (?, ?, ?, ?, ?, ?, NULL)''',
      [
        tokenHash,
        sessionId,
        adminUserId,
        now.toIso8601String(),
        now.add(ttl).toIso8601String(),
        now.toIso8601String(),
      ],
    );
  }

  AdminSessionRecord? adminSessionForTokenHash(String tokenHash) {
    final rows = db.select(
        'SELECT * FROM admin_sessions WHERE token_hash = ? LIMIT 1', [tokenHash]);
    if (rows.isEmpty) return null;
    final s = _rowToAdminSession(rows.first);
    if (!s.isActive) {
      if (s.isExpired && !s.isRevoked) {
        db.execute('DELETE FROM admin_sessions WHERE token_hash = ?', [tokenHash]);
      }
      return null;
    }
    try {
      db.execute(
          'UPDATE admin_sessions SET last_seen_at = ? WHERE token_hash = ?',
          [DateTime.now().toUtc().toIso8601String(), tokenHash]);
    } catch (_) {}
    return s;
  }

  void revokeAdminSessionByTokenHash(String tokenHash) {
    db.execute(
        'UPDATE admin_sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), tokenHash]);
  }

  void revokeAllAdminSessionsForUser(String adminUserId) {
    db.execute(
        'UPDATE admin_sessions SET revoked_at = ? WHERE admin_user_id = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), adminUserId]);
  }

  /// Revokes all admin sessions except [keepSessionId] (used to keep the
  /// current session valid after password and MFA changes).
  /// Returns how many of them could still be used.
  int revokeAdminSessionsExcept(String adminUserId, {String? keepSessionId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final active = db.select(
      '''SELECT COUNT(*) AS c FROM admin_sessions
         WHERE admin_user_id = ? AND id != ? AND revoked_at IS NULL AND expires_at > ?''',
      [adminUserId, keepSessionId ?? '', now],
    ).first['c'] as int;
    if (keepSessionId != null && keepSessionId.isNotEmpty) {
      db.execute(
          '''UPDATE admin_sessions SET revoked_at = ?
             WHERE admin_user_id = ? AND id != ? AND revoked_at IS NULL''',
          [now, adminUserId, keepSessionId]);
    } else {
      revokeAllAdminSessionsForUser(adminUserId);
    }
    return active;
  }

  /// Clears ephemeral passkey pending logins/challenges for an admin (metadata only).
  /// Used on disable/reset/role-change to prevent completion of stale ceremonies.
  void clearAdminPendingLoginsForUser(String adminUserId) {
    db.execute('DELETE FROM admin_pending_logins WHERE admin_user_id = ?',
        [adminUserId]);
  }

  void clearAdminWebAuthnChallengesForUser(String adminUserId) {
    db.execute('DELETE FROM admin_webauthn_challenges WHERE admin_user_id = ?',
        [adminUserId]);
  }

  void insertAdminAuditLog(AdminAuditRecord record) {
    db.execute(
      '''INSERT INTO admin_audit_log
         (id, actor_admin_id, actor_role, action, target_type, target_id, reason, request_id, ip, outcome, metadata_json, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        record.id,
        record.actorAdminId,
        record.actorRole,
        record.action,
        record.targetType,
        record.targetId,
        record.reason,
        record.requestId,
        record.ip,
        record.outcome,
        record.metadataJson,
        record.createdAt.toUtc().toIso8601String(),
      ],
    );
  }

  List<Map<String, dynamic>> listAdminAuditLogs({int limit = 100, int offset = 0}) {
    return listAdminAuditLogsFiltered(limit: limit, offset: offset);
  }

  ({String sql, List<Object?> args}) _auditFilter({
    String? action,
    String? actorAdminId,
    String? targetType,
    String? targetId,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) {
    final where = <String>[];
    final args = <Object?>[];

    void addEq(String col, String? value) {
      if (value == null) return;
      where.add('$col = ?');
      args.add(value);
    }

    addEq('action', action);
    addEq('actor_admin_id', actorAdminId);
    if (targetType == 'user' && targetId != null) {
      // Signing out one device is recorded about the session, but it is
      // something that was done to the user.
      where.add('''((target_type = 'user' AND target_id = ?) OR
          (target_type = 'session' AND json_extract(metadata_json, '\$.userId') = ?))''');
      args.addAll([targetId, targetId]);
    } else {
      addEq('target_type', targetType);
      addEq('target_id', targetId);
    }
    addEq('outcome', outcome);
    if (from != null) {
      where.add('created_at >= ?');
      args.add(from.toUtc().toIso8601String());
    }
    if (to != null) {
      where.add('created_at <= ?');
      args.add(to.toUtc().toIso8601String());
    }

    return (
      sql: where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}',
      args: args,
    );
  }

  /// Entries that [listAdminAuditLogsFiltered] finds with the same filter.
  int countAdminAuditLogsFiltered({
    String? action,
    String? actorAdminId,
    String? targetType,
    String? targetId,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) {
    final filter = _auditFilter(
        action: action,
        actorAdminId: actorAdminId,
        targetType: targetType,
        targetId: targetId,
        outcome: outcome,
        from: from,
        to: to);
    return db
        .select('SELECT COUNT(*) AS c FROM admin_audit_log ${filter.sql}',
            filter.args)
        .first['c'] as int;
  }

  List<Map<String, dynamic>> listAdminAuditLogsFiltered({
    int limit = 100,
    int offset = 0,
    String? action,
    String? actorAdminId,
    String? targetType,
    String? targetId,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) {
    final filter = _auditFilter(
        action: action,
        actorAdminId: actorAdminId,
        targetType: targetType,
        targetId: targetId,
        outcome: outcome,
        from: from,
        to: to);
    final rows = db.select(
      '''SELECT id, actor_admin_id, actor_role, action, target_type, target_id, reason, request_id, ip, outcome, metadata_json, created_at,
           (SELECT username FROM admin_users WHERE id = actor_admin_id) AS actor_username,
           CASE target_type
             WHEN 'user' THEN (SELECT username FROM users WHERE id = target_id)
             WHEN 'admin_user' THEN (SELECT username FROM admin_users WHERE id = target_id)
           END AS target_username
         FROM admin_audit_log
         ${filter.sql}
         ORDER BY created_at DESC, id
         LIMIT ? OFFSET ?''',
      [...filter.args, limit, offset],
    );
    return rows.map(_rowToAdminAuditJson).toList();
  }

  /// Controlled audit-log prune. Deletes rows older than [cutoff] ONLY.
  ///
  /// The audit table is append-only via triggers; this method temporarily drops
  /// the delete/update guards inside a single IMMEDIATE transaction, performs the
  /// delete, recreates the guards, then commits. It returns the number of deleted
  /// rows. Callers MUST audit the result (counts only) as a normal audit insert
  /// after this returns (insert is allowed by triggers).
  ///
  /// If [retentionDays] <= 0, this is a no-op and returns 0.
  int pruneAdminAuditLogs({required int retentionDays}) {
    if (retentionDays <= 0) return 0;
    final cutoff = DateTime.now()
        .toUtc()
        .subtract(Duration(days: retentionDays))
        .toIso8601String();
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute('DROP TRIGGER IF EXISTS trg_admin_audit_log_no_update');
      db.execute('DROP TRIGGER IF EXISTS trg_admin_audit_log_no_delete');
      db.execute('DELETE FROM admin_audit_log WHERE created_at < ?', [cutoff]);
      final deleted =
          db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
      db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_update
        BEFORE UPDATE ON admin_audit_log
        BEGIN
          SELECT RAISE(ABORT, 'admin_audit_log is append-only');
        END;
      ''');
      db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_delete
        BEFORE DELETE ON admin_audit_log
        BEGIN
          SELECT RAISE(ABORT, 'admin_audit_log is append-only');
        END;
      ''');
      db.execute('COMMIT');
      return deleted;
    } catch (_) {
      try {
        // Best-effort restore guards before rollback/after failure.
        db.execute('''
          CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_update
          BEFORE UPDATE ON admin_audit_log
          BEGIN
            SELECT RAISE(ABORT, 'admin_audit_log is append-only');
          END;
        ''');
        db.execute('''
          CREATE TRIGGER IF NOT EXISTS trg_admin_audit_log_no_delete
          BEFORE DELETE ON admin_audit_log
          BEGIN
            SELECT RAISE(ABORT, 'admin_audit_log is append-only');
          END;
        ''');
      } catch (_) {}
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      rethrow;
    }
  }

  /// Safe aggregate counts for abuse/rate-limit summary (metadata only).
  /// Returns action/outcome counts from audit log since [since].
  List<Map<String, dynamic>> countAdminAuditActionsSince(DateTime since,
      {int limit = 200}) {
    final rows = db.select('''
      SELECT action, outcome, COUNT(*) AS c
      FROM admin_audit_log
      WHERE created_at >= ?
      GROUP BY action, outcome
      ORDER BY c DESC, action ASC, outcome ASC
      LIMIT ?
    ''', [since.toUtc().toIso8601String(), limit]);
    return rows
        .map((r) => <String, dynamic>{
              'action': r['action'],
              'outcome': r['outcome'],
              'count': (r['c'] as int?) ?? 0,
            })
        .toList();
  }

  Map<String, dynamic> _rowToAdminAuditJson(Row row) {
    return <String, dynamic>{
      'id': row['id'],
      'actorAdminId': row['actor_admin_id'],
      'actorUsername': row['actor_username'],
      'actorRole': row['actor_role'],
      'action': row['action'],
      'targetType': row['target_type'],
      'targetId': row['target_id'],
      'targetUsername': row['target_username'],
      'reason': row['reason'],
      'requestId': row['request_id'],
      'ip': row['ip'],
      'outcome': row['outcome'],
      'metadataJson': row['metadata_json'],
      'createdAt': row['created_at'],
    };
  }

  AdminUserRecord _rowToAdminUser(Row row) {
    String? strOpt(String col) {
      try {
        final v = row[col];
        return v is String && v.isNotEmpty ? v : null;
      } catch (_) {
        return null;
      }
    }

    int? intOpt(String col) {
      try {
        final v = row[col];
        if (v is int) return v;
        if (v is num) return v.toInt();
        return null;
      } catch (_) {
        return null;
      }
    }

    DateTime? dtOpt(String col) {
      try {
        return _dt(row[col]);
      } catch (_) {
        return null;
      }
    }

    return AdminUserRecord(
      id: row['id'] as String,
      username: row['username'] as String,
      passwordHash: row['password_hash'] as String,
      role: row['role'] as String,
      createdAt: _dt(row['created_at']) ?? DateTime.now().toUtc(),
      disabledAt: _dt(row['disabled_at']),
      lastLoginAt: _dt(row['last_login_at']),
      mfaSecret: strOpt('mfa_secret'),
      mfaEnabledAt: _dt(row['mfa_enabled_at']),
      mfaPendingSecret: strOpt('mfa_pending_secret'),
      mfaLastUsedStep: intOpt('mfa_last_used_step'),
      mfaFailedAttempts: intOpt('mfa_failed_attempts') ?? 0,
      mfaLockedUntil: dtOpt('mfa_locked_until'),
      mustChangePassword: intOpt('must_change_password') == 1,
    );
  }

  AdminSessionRecord _rowToAdminSession(Row row) {
    return AdminSessionRecord(
      tokenHash: row['token_hash'] as String,
      id: row['id'] as String,
      adminUserId: row['admin_user_id'] as String,
      createdAt: _dt(row['created_at']) ?? DateTime.now().toUtc(),
      expiresAt: _dt(row['expires_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastSeenAt: _dt(row['last_seen_at']),
      revokedAt: _dt(row['revoked_at']),
    );
  }

  // --- encryptboxes (ciphertext-only) ---
  List<EncryptBoxDto> listActive({required String userId}) {
    final rows = db.select(
      'SELECT * FROM encryptboxes WHERE deleted_at IS NULL AND user_id = ? ORDER BY updated_at DESC',
      [userId],
    );
    return rows.map(_rowToDto).toList();
  }

  EncryptBoxDto? getById(String id, {required String userId}) {
    final rows = db.select(
      'SELECT * FROM encryptboxes WHERE id = ? AND user_id = ? LIMIT 1',
      [id, userId],
    );
    if (rows.isEmpty) return null;
    return _rowToDto(rows.first);
  }

  /// Returns the owning userId for an encryptbox id, or null if not found.
  /// Used for ownership guards (must not leak record contents cross-user).
  String? ownerUserIdForEncryptBox(String id) {
    final rows = db.select(
      'SELECT user_id FROM encryptboxes WHERE id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    final v = rows.first['user_id'];
    return v is String ? v : null;
  }

  static bool _sameContent(EncryptBoxDto a, EncryptBoxDto b) {
    bool sameBytes(List<int> x, List<int> y) {
      if (identical(x, y)) return true;
      if (x.length != y.length) return false;
      for (var i = 0; i < x.length; i++) {
        if (x[i] != y[i]) return false;
      }
      return true;
    }

    bool sameDt(DateTime? x, DateTime? y) {
      if (x == null && y == null) return true;
      if (x == null || y == null) return false;
      return x.toUtc().isAtSameMomentAs(y.toUtc());
    }

    return a.userId == b.userId &&
        a.algorithm == b.algorithm &&
        a.codecrypt == b.codecrypt &&
        sameBytes(a.cipherText, b.cipherText) &&
        sameBytes(a.nonce, b.nonce) &&
        sameBytes(a.mac, b.mac) &&
        sameDt(a.latestDecryptionAt, b.latestDecryptionAt) &&
        sameDt(a.scheduleAt, b.scheduleAt) &&
        sameDt(a.deletedAt, b.deletedAt) &&
        a.reminderEnabled == b.reminderEnabled &&
        // updatedAt intentionally ignored: a re-push of the same payload is
        // idempotent even if timestamps were clamped/normalized differently.
        a.keyVersion == b.keyVersion &&
        a.dekWrapAlg == b.dekWrapAlg &&
        // Clients wrap the note key again for every push, with a new nonce, so
        // the wrapped bytes differ although the key inside is the same.
        (a.dekWrapCipherText == null) == (b.dekWrapCipherText == null);
  }

  /// LWW upsert by updatedAt. Returns the stored record and whether it was accepted.
  /// Server is authoritative on tie-breaker: when timestamps are equal, existing wins.
  /// Re-pushing an identical record is treated as an idempotent accept (no-op) so
  /// sync retries do not surface spurious conflicts.
  ({EncryptBoxDto record, bool accepted, bool conflict}) upsertLww(
      EncryptBoxDto dto,
      {bool touchUpdatedAt = true}) {
    if (dto.id == null || dto.id!.isEmpty) {
      throw ArgumentError('id is required');
    }
    final existingRows = db.select(
      'SELECT * FROM encryptboxes WHERE id = ? LIMIT 1',
      [dto.id],
    );
    final now = DateTime.now().toUtc();
    // Clamp future timestamps to limit clock-skew abuse; still accept the write.
    var incomingUpdatedAt = dto.updatedAt?.toUtc() ?? now;
    final maxFuture = now.add(const Duration(minutes: 5));
    var deletedAt = dto.deletedAt;
    if (incomingUpdatedAt.isAfter(maxFuture)) {
      // The deletion moves along: apps tell a note in the recycle bin from one
      // deleted forever by which of the two dates is later.
      deletedAt = deletedAt?.subtract(incomingUpdatedAt.difference(now));
      incomingUpdatedAt = now;
    }

    if (existingRows.isNotEmpty) {
      final existing = _rowToDto(existingRows.first);
      // Ownership guard: do not allow overwriting another user's record.
      if (existing.userId != null &&
          dto.userId != null &&
          existing.userId != dto.userId) {
        return (record: existing, accepted: false, conflict: true);
      }
      final existingUpdatedAt = existing.updatedAt?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      // LWW: accept only if incoming is strictly newer.
      if (!incomingUpdatedAt.isAfter(existingUpdatedAt)) {
        // Idempotent replay: the client is re-sending a record the server
        // already has (common after pull-then-push). Treat as accepted no-op
        // to avoid endless "synced conflicts" while keeping real conflicts.
        final incoming = dto.copyWith(
          userId: dto.userId,
          updatedAt: incomingUpdatedAt,
        );
        if (_sameContent(existing, incoming)) {
          return (record: existing, accepted: true, conflict: false);
        }
        return (record: existing, accepted: false, conflict: true);
      }
    }

    final stored = EncryptBoxDto(
      id: dto.id,
      userId: dto.userId,
      algorithm: dto.algorithm,
      codecrypt: dto.codecrypt,
      cipherText: dto.cipherText,
      nonce: dto.nonce,
      mac: dto.mac,
      latestDecryptionAt: dto.latestDecryptionAt,
      scheduleAt: dto.scheduleAt,
      deletedAt: deletedAt,
      reminderEnabled: dto.reminderEnabled,
      updatedAt: touchUpdatedAt ? incomingUpdatedAt : (dto.updatedAt ?? now),
      keyVersion: dto.keyVersion,
      dekWrapAlg: dto.dekWrapAlg,
      dekWrapNonce: dto.dekWrapNonce,
      dekWrapCipherText: dto.dekWrapCipherText,
      dekWrapMac: dto.dekWrapMac,
    );
    _upsertRow(stored);
    return (record: stored, accepted: true, conflict: false);
  }

  void upsert(EncryptBoxDto dto) {
    _upsertRow(
        dto.copyWith(updatedAt: dto.updatedAt ?? DateTime.now().toUtc()));
  }

  void _upsertRow(EncryptBoxDto dto) {
    db.execute('''
      INSERT INTO encryptboxes (id, user_id, algorithm, codecrypt, cipher_text, nonce, mac, latest_decryption_at, schedule_at, deleted_at, reminder_enabled, updated_at, key_version, dek_wrap_alg, dek_wrap_nonce, dek_wrap_cipher_text, dek_wrap_mac, received_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        user_id=excluded.user_id,
        algorithm=excluded.algorithm,
        codecrypt=excluded.codecrypt,
        cipher_text=excluded.cipher_text,
        nonce=excluded.nonce,
        mac=excluded.mac,
        latest_decryption_at=excluded.latest_decryption_at,
        schedule_at=excluded.schedule_at,
        deleted_at=excluded.deleted_at,
        reminder_enabled=excluded.reminder_enabled,
        updated_at=excluded.updated_at,
        key_version=excluded.key_version,
        dek_wrap_alg=excluded.dek_wrap_alg,
        dek_wrap_nonce=excluded.dek_wrap_nonce,
        dek_wrap_cipher_text=excluded.dek_wrap_cipher_text,
        dek_wrap_mac=excluded.dek_wrap_mac,
        received_at=excluded.received_at
    ''', [
      dto.id,
      dto.userId,
      dto.algorithm,
      dto.codecrypt,
      jsonEncode(dto.cipherText),
      jsonEncode(dto.nonce),
      jsonEncode(dto.mac),
      dto.latestDecryptionAt?.toUtc().toIso8601String(),
      dto.scheduleAt?.toUtc().toIso8601String(),
      dto.deletedAt?.toUtc().toIso8601String(),
      dto.reminderEnabled ? 1 : 0,
      dto.updatedAt?.toUtc().toIso8601String(),
      dto.keyVersion,
      dto.dekWrapAlg,
      dto.dekWrapNonce,
      dto.dekWrapCipherText,
      dto.dekWrapMac,
      _nextReceivedAt(db),
    ]);
  }

  /// Delta sync pull: records received after [since], in arrival order.
  ///
  /// Ordered by when the server received a change, not by the client's
  /// `updatedAt`: a device that was offline uploads changes with old edit times,
  /// and devices whose cursor is already past those times must still get them.
  /// Arrival times are unique, so [since] alone is an exact cursor.
  List<({EncryptBoxDto box, DateTime receivedAt})> listChangedSince({
    required String userId,
    DateTime? since,
    required int limit,
  }) {
    if (limit <= 0) return const [];
    final rows = db.select(
      '''SELECT * FROM encryptboxes
         WHERE user_id = ? AND received_at > ?
         ORDER BY received_at ASC
         LIMIT ?''',
      [userId, since?.microsecondsSinceEpoch ?? 0, limit],
    );
    return [
      for (final row in rows)
        (
          box: _rowToDto(row),
          receivedAt: DateTime.fromMicrosecondsSinceEpoch(
              row['received_at'] as int,
              isUtc: true),
        ),
    ];
  }

  /// Basic readiness check: DB is open and required schema is present.
  bool isReady() {
    try {
      db.select('SELECT 1 AS ok');
      final rows = db.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name IN ("
        "'users','sessions','refresh_tokens','encryptboxes','user_key_bundles','user_settings',"
        "'admin_users','admin_sessions','admin_audit_log','admin_mfa_recovery_codes',"
        "'admin_webauthn_credentials','admin_webauthn_challenges','admin_pending_logins')",
      );
      return rows.length == 13;
    } catch (_) {
      return false;
    }
  }

  void close() => db.dispose();

  EncryptBoxDto _rowToDto(Row row) {
    List<int> bytes(String col) =>
        (jsonDecode(row[col] as String) as List).cast<int>();
    DateTime? dt(String col) {
      final v = row[col];
      return v is String && v.isNotEmpty ? DateTime.parse(v) : null;
    }

    DateTime? dtOpt(String col) {
      try {
        final v = row[col];
        return v is String && v.isNotEmpty ? DateTime.parse(v) : null;
      } catch (_) {
        return null;
      }
    }

    String? strOpt(String col) {
      try {
        final v = row[col];
        return v is String && v.isNotEmpty ? v : null;
      } catch (_) {
        return null;
      }
    }

    int? intOpt(String col) {
      try {
        final v = row[col];
        return v is int ? v : null;
      } catch (_) {
        return null;
      }
    }

    return EncryptBoxDto(
      id: row['id'] as String,
      userId: row['user_id'] as String?,
      algorithm: row['algorithm'] as String,
      codecrypt: row['codecrypt'] as int?,
      cipherText: bytes('cipher_text'),
      nonce: bytes('nonce'),
      mac: bytes('mac'),
      latestDecryptionAt: dt('latest_decryption_at'),
      scheduleAt: dt('schedule_at'),
      deletedAt: dt('deleted_at'),
      reminderEnabled: (row['reminder_enabled'] as int) == 1,
      updatedAt: dtOpt('updated_at'),
      keyVersion: intOpt('key_version'),
      dekWrapAlg: strOpt('dek_wrap_alg'),
      dekWrapNonce: strOpt('dek_wrap_nonce'),
      dekWrapCipherText: strOpt('dek_wrap_cipher_text'),
      dekWrapMac: strOpt('dek_wrap_mac'),
    );
  }

  // --- admin WebAuthn/passkeys (admin auth only) ---
  void insertAdminWebAuthnChallenge({
    required String id,
    String? adminUserId,
    required String sessionPurpose,
    required String challengeHash,
    required String rpId,
    String? origin,
    required String userVerification,
    required DateTime expiresAt,
    String? metadataJson,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      '''INSERT INTO admin_webauthn_challenges
         (id, admin_user_id, session_purpose, challenge_hash, rp_id, origin, user_verification, expires_at, used_at, created_at, metadata_json)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?)''',
      [
        id,
        adminUserId,
        sessionPurpose,
        challengeHash,
        rpId,
        origin,
        userVerification,
        expiresAt.toUtc().toIso8601String(),
        now,
        metadataJson,
      ],
    );
  }

  AdminWebAuthnChallengeRecord? getAdminWebAuthnChallenge(String id) {
    final rows = db.select(
        'SELECT * FROM admin_webauthn_challenges WHERE id = ? LIMIT 1', [id]);
    if (rows.isEmpty) return null;
    return _rowToAdminWebAuthnChallenge(rows.first);
  }

  bool consumeAdminWebAuthnChallenge(String id,
      {String? adminUserId, String? purpose}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final where = StringBuffer(
        'id = ? AND used_at IS NULL AND expires_at > ?');
    final args = <Object?>[id, now];
    if (adminUserId != null) {
      where.write(' AND admin_user_id = ?');
      args.add(adminUserId);
    }
    if (purpose != null) {
      where.write(' AND session_purpose = ?');
      args.add(purpose);
    }
    db.execute(
        'UPDATE admin_webauthn_challenges SET used_at = ? WHERE ${where.toString()}',
        [now, ...args]);
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  void insertAdminWebAuthnCredential({
    required String id,
    required String adminUserId,
    required String credentialIdB64,
    required String publicKeyCborB64,
    required int publicKeyAlg,
    required int signCount,
    String? transportsJson,
    String? aaguid,
    String? name,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      '''INSERT INTO admin_webauthn_credentials
         (id, admin_user_id, credential_id_b64, public_key_cbor, public_key_alg, sign_count, transports_json, aaguid, name, created_at, last_used_at, revoked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, NULL)''',
      [
        id,
        adminUserId,
        credentialIdB64,
        publicKeyCborB64,
        publicKeyAlg,
        signCount,
        transportsJson,
        aaguid,
        name,
        now,
      ],
    );
  }

  AdminWebAuthnCredentialRecord? getAdminWebAuthnCredentialByCredentialId(
      String credentialIdB64) {
    final rows = db.select(
        'SELECT * FROM admin_webauthn_credentials WHERE credential_id_b64 = ? LIMIT 1',
        [credentialIdB64]);
    if (rows.isEmpty) return null;
    return _rowToAdminWebAuthnCredential(rows.first);
  }

  AdminWebAuthnCredentialRecord? getAdminWebAuthnCredentialById(String id,
      {String? adminUserId}) {
    final rows = adminUserId == null
        ? db.select(
            'SELECT * FROM admin_webauthn_credentials WHERE id = ? LIMIT 1', [id])
        : db.select(
            'SELECT * FROM admin_webauthn_credentials WHERE id = ? AND admin_user_id = ? LIMIT 1',
            [id, adminUserId]);
    if (rows.isEmpty) return null;
    return _rowToAdminWebAuthnCredential(rows.first);
  }

  List<AdminWebAuthnCredentialRecord> listAdminWebAuthnCredentials(
      String adminUserId,
      {bool includeRevoked = false}) {
    final rows = db.select(
      includeRevoked
          ? 'SELECT * FROM admin_webauthn_credentials WHERE admin_user_id = ? ORDER BY created_at DESC'
          : 'SELECT * FROM admin_webauthn_credentials WHERE admin_user_id = ? AND revoked_at IS NULL ORDER BY created_at DESC',
      [adminUserId],
    );
    return rows.map(_rowToAdminWebAuthnCredential).toList();
  }

  bool revokeAdminWebAuthnCredential(String id, {required String adminUserId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      'UPDATE admin_webauthn_credentials SET revoked_at = ? WHERE id = ? AND admin_user_id = ? AND revoked_at IS NULL',
      [now, id, adminUserId],
    );
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  void revokeAllAdminWebAuthnCredentials(String adminUserId) => db.execute(
        'UPDATE admin_webauthn_credentials SET revoked_at = ? WHERE admin_user_id = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), adminUserId],
      );

  void updateAdminWebAuthnCredentialUse(String id, {required int signCount}) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      'UPDATE admin_webauthn_credentials SET sign_count = ?, last_used_at = ? WHERE id = ?',
      [signCount, now, id],
    );
  }

  void createAdminPendingLogin({
    required String id,
    required String adminUserId,
    required DateTime expiresAt,
    String? challengeHash,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    db.execute(
      '''INSERT INTO admin_pending_logins (id, admin_user_id, challenge_hash, expires_at, used_at, created_at)
         VALUES (?, ?, ?, ?, NULL, ?)''',
      [id, adminUserId, challengeHash, expiresAt.toUtc().toIso8601String(), now],
    );
  }

  AdminPendingLoginRecord? getAdminPendingLogin(String id) {
    final rows = db
        .select('SELECT * FROM admin_pending_logins WHERE id = ? LIMIT 1', [id]);
    if (rows.isEmpty) return null;
    return _rowToAdminPendingLogin(rows.first);
  }

  bool consumeAdminPendingLogin(String id, {String? adminUserId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    if (adminUserId == null) {
      db.execute(
          'UPDATE admin_pending_logins SET used_at = ? WHERE id = ? AND used_at IS NULL AND expires_at > ?',
          [now, id, now]);
    } else {
      db.execute(
          'UPDATE admin_pending_logins SET used_at = ? WHERE id = ? AND admin_user_id = ? AND used_at IS NULL AND expires_at > ?',
          [now, id, adminUserId, now]);
    }
    final changed = db.select('SELECT changes() AS c').first['c'] as int? ?? 0;
    return changed > 0;
  }

  void setAdminPendingLoginChallengeHash(String id, String challengeHash) {
    db.execute('UPDATE admin_pending_logins SET challenge_hash = ? WHERE id = ?',
        [challengeHash, id]);
  }

  AdminWebAuthnCredentialRecord _rowToAdminWebAuthnCredential(Row row) {
    return AdminWebAuthnCredentialRecord(
      id: row['id'] as String,
      adminUserId: row['admin_user_id'] as String,
      credentialIdB64: row['credential_id_b64'] as String,
      publicKeyCborB64: row['public_key_cbor'] as String,
      publicKeyAlg: (row['public_key_alg'] as int?) ?? -7,
      signCount: (row['sign_count'] as int?) ?? 0,
      transportsJson: row['transports_json'] as String?,
      aaguid: row['aaguid'] as String?,
      name: row['name'] as String?,
      createdAt: _dt(row['created_at']) ?? DateTime.now().toUtc(),
      lastUsedAt: _dt(row['last_used_at']),
      revokedAt: _dt(row['revoked_at']),
    );
  }

  AdminWebAuthnChallengeRecord _rowToAdminWebAuthnChallenge(Row row) {
    return AdminWebAuthnChallengeRecord(
      id: row['id'] as String,
      adminUserId: row['admin_user_id'] as String?,
      sessionPurpose: row['session_purpose'] as String,
      challengeHash: row['challenge_hash'] as String,
      rpId: row['rp_id'] as String,
      origin: row['origin'] as String?,
      userVerification: row['user_verification'] as String,
      expiresAt: _dt(row['expires_at']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      usedAt: _dt(row['used_at']),
      createdAt: _dt(row['created_at']) ?? DateTime.now().toUtc(),
      metadataJson: row['metadata_json'] as String?,
    );
  }

  AdminPendingLoginRecord _rowToAdminPendingLogin(Row row) {
    return AdminPendingLoginRecord(
      id: row['id'] as String,
      adminUserId: row['admin_user_id'] as String,
      challengeHash: row['challenge_hash'] as String?,
      expiresAt: _dt(row['expires_at']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      usedAt: _dt(row['used_at']),
      createdAt: _dt(row['created_at']) ?? DateTime.now().toUtc(),
    );
  }

  // --- profile settings (ciphertext-only) ---

  /// The settings of a user that changed after revision [after].
  List<UserSettingRecord> listUserSettings(String userId, {int after = 0}) => db
      .select(
        'SELECT * FROM user_settings WHERE user_id = ? AND revision > ? '
        'ORDER BY revision',
        [userId, after],
      )
      .map(_userSetting)
      .toList();

  UserSettingRecord _userSetting(Row row) => UserSettingRecord(
        name: row['name'] as String,
        nonce: row['nonce'] as String,
        cipherText: row['cipher_text'] as String,
        mac: row['mac'] as String,
        updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
        revision: row['revision'] as int,
      );

  /// Stores a setting unless the server has the same or a newer one, which is
  /// returned then. Times ahead of the server are clamped like those of notes.
  ({UserSettingRecord record, bool accepted}) upsertUserSettingLww({
    required String userId,
    required String name,
    required String nonce,
    required String cipherText,
    required String mac,
    required DateTime updatedAt,
  }) {
    final now = DateTime.now().toUtc();
    final at = updatedAt.isAfter(now.add(const Duration(minutes: 5)))
        ? now
        : updatedAt.toUtc();
    final all = listUserSettings(userId);
    final existing = all.where((e) => e.name == name).firstOrNull;
    if (existing != null && !at.isAfter(existing.updatedAt)) {
      return (record: existing, accepted: false);
    }
    final record = UserSettingRecord(
      name: name,
      nonce: nonce,
      cipherText: cipherText,
      mac: mac,
      updatedAt: at,
      revision: (all.lastOrNull?.revision ?? 0) + 1,
    );
    db.execute('''
      INSERT INTO user_settings
        (user_id, name, nonce, cipher_text, mac, updated_at, revision)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(user_id, name) DO UPDATE SET
        nonce=excluded.nonce,
        cipher_text=excluded.cipher_text,
        mac=excluded.mac,
        updated_at=excluded.updated_at,
        revision=excluded.revision
    ''', [
      userId,
      name,
      nonce,
      cipherText,
      mac,
      at.toIso8601String(),
      record.revision,
    ]);
    return (record: record, accepted: true);
  }

  // --- key bundles (E2E envelope, ciphertext-only) ---
  UserKeyBundleRecord? getKeyBundle(String userId) {
    final rows = db.select(
        'SELECT * FROM user_key_bundles WHERE user_id = ? LIMIT 1', [userId]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    DateTime parseDt(String col) {
      final v = row[col];
      return v is String && v.isNotEmpty
          ? (DateTime.tryParse(v)?.toUtc() ?? DateTime.now().toUtc())
          : DateTime.now().toUtc();
    }

    DateTime? parseDtOpt(String col) {
      try {
        final v = row[col];
        if (v is String && v.isNotEmpty) return DateTime.tryParse(v)?.toUtc();
      } catch (_) {}
      return null;
    }

    int? parseIntOpt(String col) {
      try {
        final v = row[col];
        return v is int ? v : null;
      } catch (_) {}
      return null;
    }

    final paramsRaw = row['kdf_params_json'] as String;
    final decoded = jsonDecode(paramsRaw);
    final params = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
    return UserKeyBundleRecord(
      userId: row['user_id'] as String,
      version: (row['version'] as int?) ?? 1,
      kdfName: row['kdf_name'] as String,
      kdfSalt: row['kdf_salt'] as String,
      kdfParams: params,
      wrapAlg: row['wrap_alg'] as String,
      amkNonce: row['amk_nonce'] as String,
      amkCipherText: row['amk_cipher_text'] as String,
      amkMac: row['amk_mac'] as String,
      createdAt: parseDt('created_at'),
      updatedAt: parseDt('updated_at'),
      rotatedAt: parseDtOpt('rotated_at'),
      previousVersion: parseIntOpt('previous_version'),
    );
  }

  /// Upsert key bundle (ciphertext-only metadata).
  ///
  /// Supports:
  /// - initial create
  /// - password-change rewrap (same version, new wrapped AMK / new KDF params)
  /// - AMK rotation (version increases; previous_version/rotated_at metadata)
  ///
  /// Version downgrades are rejected by the route; this method persists what it
  /// is given.
  UserKeyBundleRecord upsertKeyBundle({
    required String userId,
    required int version,
    required String kdfName,
    required String kdfSalt,
    required Map<String, dynamic> kdfParams,
    required String wrapAlg,
    required String amkNonce,
    required String amkCipherText,
    required String amkMac,
    DateTime? rotatedAt,
    int? previousVersion,
  }) {
    final now = DateTime.now().toUtc();
    final existing = getKeyBundle(userId);
    final createdAt = existing?.createdAt ?? now;
    final effectiveRotatedAt = rotatedAt ?? existing?.rotatedAt;
    final effectivePreviousVersion =
        previousVersion ?? existing?.previousVersion;
    db.execute('''
      INSERT INTO user_key_bundles
        (user_id, version, kdf_name, kdf_salt, kdf_params_json, wrap_alg, amk_nonce, amk_cipher_text, amk_mac, created_at, updated_at, rotated_at, previous_version)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(user_id) DO UPDATE SET
        version=excluded.version,
        kdf_name=excluded.kdf_name,
        kdf_salt=excluded.kdf_salt,
        kdf_params_json=excluded.kdf_params_json,
        wrap_alg=excluded.wrap_alg,
        amk_nonce=excluded.amk_nonce,
        amk_cipher_text=excluded.amk_cipher_text,
        amk_mac=excluded.amk_mac,
        updated_at=excluded.updated_at,
        rotated_at=excluded.rotated_at,
        previous_version=excluded.previous_version
    ''', [
      userId,
      version,
      kdfName,
      kdfSalt,
      jsonEncode(kdfParams),
      wrapAlg,
      amkNonce,
      amkCipherText,
      amkMac,
      createdAt.toIso8601String(),
      now.toIso8601String(),
      effectiveRotatedAt?.toUtc().toIso8601String(),
      effectivePreviousVersion,
    ]);
    return getKeyBundle(userId)!;
  }
}
