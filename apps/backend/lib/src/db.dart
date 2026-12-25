import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'models/encryptbox.dart';

class AuthUserRecord {
  AuthUserRecord({required this.id, required this.username, required this.salt, required this.passwordHash});
  final String id;
  final String username;
  final String salt;
  final String passwordHash;
}

/// SQLite persistence for ciphertext-only encryptboxes and minimal auth.
/// NOTE: Password hashing is scaffold-level (sha256+salt). Replace with a slow
/// KDF (Argon2id/bcrypt/scrypt/PBKDF2) for production.
class AppDb {
  AppDb(this.db);
  final Database db;

  static AppDb open([String path = 'cotton_backend.db']) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON;');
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
        user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');
    // Best-effort migration for existing local DBs.
    try { db.execute('ALTER TABLE sessions ADD COLUMN expires_at TEXT'); } catch (_) {}
    db.execute('''
      CREATE TABLE IF NOT EXISTS refresh_tokens (
        token_hash TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        revoked_at TEXT,
        replaced_by TEXT,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      );
    ''');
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
    try { db.execute('ALTER TABLE encryptboxes ADD COLUMN updated_at TEXT'); } catch (_) {}
    return AppDb(db);
  }

  // --- auth ---
  AuthUserRecord? findUserByUsername(String username) {
    final rows = db.select('SELECT * FROM users WHERE username = ? LIMIT 1', [username]);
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
      [user.id, user.username, user.salt, user.passwordHash, DateTime.now().toUtc().toIso8601String()],
    );
  }

  void createSession({required String tokenHash, required String userId, Duration ttl = const Duration(minutes: 15)}) {
    final now = DateTime.now().toUtc();
    db.execute(
      'INSERT INTO sessions (token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)',
      [tokenHash, userId, now.toIso8601String(), now.add(ttl).toIso8601String()],
    );
  }

  String? userIdForTokenHash(String tokenHash) {
    final rows = db.select('SELECT user_id, expires_at FROM sessions WHERE token_hash = ? LIMIT 1', [tokenHash]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final expiresAt = row['expires_at'];
    if (expiresAt is String && expiresAt.isNotEmpty) {
      final exp = DateTime.tryParse(expiresAt);
      if (exp != null && exp.isBefore(DateTime.now().toUtc())) {
        deleteSession(tokenHash);
        return null;
      }
    }
    return row['user_id'] as String;
  }

  void deleteSession(String tokenHash) {
    db.execute('DELETE FROM sessions WHERE token_hash = ?', [tokenHash]);
  }

  void createRefreshToken({required String tokenHash, required String userId, Duration ttl = const Duration(days: 30)}) {
    final now = DateTime.now().toUtc();
    db.execute(
      'INSERT INTO refresh_tokens (token_hash, user_id, created_at, expires_at, revoked_at, replaced_by) VALUES (?, ?, ?, ?, NULL, NULL)',
      [tokenHash, userId, now.toIso8601String(), now.add(ttl).toIso8601String()],
    );
  }

  String? userIdForRefreshTokenHash(String tokenHash) {
    final rows = db.select('SELECT user_id, expires_at, revoked_at FROM refresh_tokens WHERE token_hash = ? LIMIT 1', [tokenHash]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (row['revoked_at'] != null) return null;
    final expiresAt = row['expires_at'];
    if (expiresAt is String && expiresAt.isNotEmpty) {
      final exp = DateTime.tryParse(expiresAt);
      if (exp != null && exp.isBefore(DateTime.now().toUtc())) return null;
    }
    return row['user_id'] as String;
  }

  void revokeRefreshToken(String tokenHash, {String? replacedBy}) {
    db.execute('UPDATE refresh_tokens SET revoked_at = ?, replaced_by = ? WHERE token_hash = ?',
        [DateTime.now().toUtc().toIso8601String(), replacedBy, tokenHash]);
  }

  void revokeAllUserRefreshTokens(String userId) {
    db.execute('UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL',
        [DateTime.now().toUtc().toIso8601String(), userId]);
  }

  // --- encryptboxes (ciphertext-only) ---
  List<EncryptBoxDto> listActive({required String userId}) {
    final rows = db.select(
      'SELECT * FROM encryptboxes WHERE deleted_at IS NULL AND user_id = ? ORDER BY rowid DESC',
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

  void upsert(EncryptBoxDto dto) {
    final updatedAt = DateTime.now().toUtc().toIso8601String();
    db.execute('''
      INSERT INTO encryptboxes (id, user_id, algorithm, codecrypt, cipher_text, nonce, mac, latest_decryption_at, schedule_at, deleted_at, reminder_enabled, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
        updated_at=excluded.updated_at
    ''', [
      dto.id,
      dto.userId,
      dto.algorithm,
      dto.codecrypt,
      jsonEncode(dto.cipherText),
      jsonEncode(dto.nonce),
      jsonEncode(dto.mac),
      dto.latestDecryptionAt?.toIso8601String(),
      dto.scheduleAt?.toIso8601String(),
      dto.deletedAt?.toIso8601String(),
      dto.reminderEnabled ? 1 : 0,
      updatedAt,
    ]);
  }

  void close() => db.dispose();

  EncryptBoxDto _rowToDto(Row row) {
    List<int> bytes(String col) => (jsonDecode(row[col] as String) as List).cast<int>();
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
    );
  }
}
