import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'models/encryptbox.dart';

class AuthUserRecord {
  AuthUserRecord({
    required this.id,
    required this.username,
    required this.salt,
    required this.passwordHash,
  });
  final String id;
  final String username;
  final String salt;
  final String passwordHash;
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

/// SQLite persistence. Ciphertext-only for encryptboxes (no plaintext/PIN/key).
class AppDb {
  AppDb(this.db);
  final Database db;

  static AppDb open([String path = 'cotton_backend.db']) {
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
    return AppDb(db);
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

  /// LWW upsert by updatedAt. Returns the stored record and whether it was accepted.
  /// Server is authoritative on tie-breaker: when timestamps are equal, existing wins
  /// (stable/idempotent) unless there is no existing record.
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
    if (incomingUpdatedAt.isAfter(maxFuture)) incomingUpdatedAt = now;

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
      deletedAt: dto.deletedAt,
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
        "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('users','sessions','refresh_tokens','encryptboxes','user_key_bundles')",
      );
      return rows.length == 5;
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
