import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';

import '../core/exceptions/cotton_exception.dart';
import 'secure_storage.dart';
import 'sqflite_service.dart';
import 'tab_lock.dart';

/// The note's key cannot be opened on this device, now or later: its account
/// key is gone. Not used for a storage that fails for the moment.
class NoteKeyUnavailableException extends CryptoException {
  NoteKeyUnavailableException([Object? cause])
    : super('Note key is not available on this device', cause, errorCode);

  static const errorCode = 'crypto.note_key_unavailable';
}

/// Keeps the keys of the notes.
///
/// Every note is encrypted with a random key of its own. That key is stored
/// next to the note, wrapped (AES-256-GCM) with the account key of the local
/// user. Account keys live in secure storage and never in the database.
///
/// Wrapped form: `1.<account key version>.<nonce>.<cipher text>.<mac>`. The
/// user is authenticated too, so a key does not open under another account.
class NoteKeyVault {
  NoteKeyVault({
    SecureStorage? secureStorage,
    this._tabLock = const TabLock(),
  }) : _storage = secureStorage ?? _isolatedStorage();

  final SecureStorage _storage;
  final TabLock _tabLock;

  static const _format = '1';
  static const _keyLength = 32;
  static final _cipher = AesGcm.with256bits();

  static const _table = SqfliteService.databasecottonTableName;

  /// What the old key column holds once a note's key is wrapped.
  static const _blankKey = '[]';

  static String storageKey(int userId) => 'cotton.vault.key.$userId';

  // On Android the plugin wipes the whole storage by default when it cannot
  // read it. Losing a session that way is harmless, losing these keys is not.
  static SecureStorage _isolatedStorage() => SecureStorage(
    storage: const FlutterSecureStorage(
      aOptions: AndroidOptions(
        resetOnError: false,
        storageNamespace: 'cotton_vault',
      ),
    ),
  );

  // Changes to the account keys run one at a time, also across browser tabs:
  // two tabs that both create one would lock each other's notes for good.
  Future<void> _last = Future.value();

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _last.then((_) => _tabLock.run('cotton.vault', action));
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  // Only for opening keys. Wrapping always asks the storage, because another
  // browser tab may have replaced the account key.
  final _opened = <int, _KeyRing>{};

  /// Wraps [noteKey] for storage in the database.
  Future<String> wrap(DatabaseExecutor db, int userId, List<int> noteKey) =>
      _locked(() async {
        final ring = await _readOrCreate(db, userId);
        return _wrap(ring, userId, noteKey);
      });

  /// Opens a key made by [wrap]. Throws [NoteKeyUnavailableException] when that
  /// can never work, and [StorageException] when the storage could not be read.
  Future<List<int>> unwrap(int userId, String wrapped) async {
    final version = _versionOf(wrapped);
    if (version == null) throw NoteKeyUnavailableException();
    var ring = _opened[userId];
    if (ring?.keys[version] == null) ring = await _read(userId);
    return _unwrap(ring, userId, wrapped);
  }

  /// The key of a database row, in whichever form it is stored.
  Future<List<int>> openRow(Map<String, Object?> row) async {
    final wrapped = row['wrappedKey'] as String?;
    if (wrapped != null) return unwrap(row['userId'] as int, wrapped);
    final raw = _rawKey(row['secretKey']);
    if (raw == null) throw NoteKeyUnavailableException();
    return raw;
  }

  /// The length of a wrapped key, readable without opening it. Null when
  /// [wrapped] is not in the form made by [wrap].
  static int? keyLengthOf(String wrapped) {
    if (_versionOf(wrapped) == null) return null;
    try {
      return base64Decode(wrapped.split('.')[3]).length;
    } on FormatException {
      return null;
    }
  }

  /// Lets a user compare account keys without showing the key itself.
  Future<String> fingerprint(DatabaseExecutor db, int userId) async {
    final ring = await _locked(() => _readOrCreate(db, userId));
    final hash = await Sha256().hash([
      ...utf8.encode('cotton.account-key.fingerprint.v1|'),
      ...ring.currentKey,
    ]);
    final hex = [
      for (final b in hash.bytes.take(8)) b.toRadixString(16).padLeft(2, '0'),
    ].join().toUpperCase();
    return [
      for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4),
    ].join(' ');
  }

  /// Gives the account a new key and wraps the keys of all its notes with it.
  ///
  /// The old key is kept until the next [prepare], so notes stay readable when
  /// this stops halfway or a note is being saved meanwhile.
  Future<void> rotate(Database db, int userId) => _locked(() async {
    await _tabLock.settle();
    final old = await _readOrCreate(db, userId);
    final version = old.keys.keys.reduce(max) + 1;
    final ring = _KeyRing(version, {...old.keys, version: _randomKey()});
    await _save(userId, ring);
    await _rewrap(db, userId, ring);
  });

  /// Brings the database up to date: wraps keys that older releases stored
  /// readable, and finishes key changes. Safe to repeat after an interruption.
  ///
  /// Returns whether it wrapped any readable key.
  Future<bool> prepare(Database db) => _locked(() async {
    // Overwrite replaced values in the file instead of only unlinking them.
    await _bestEffort(() => db.rawQuery('PRAGMA secure_delete = ON'));
    final wrapped = await _wrapReadableKeys(db);

    final users = await db.rawQuery(
      'SELECT DISTINCT userId FROM $_table WHERE wrappedKey IS NOT NULL',
    );
    for (final user in users) {
      await _dropRetiredKeys(db, user['userId'] as int);
    }
    return wrapped;
  });

  Future<bool> _wrapReadableKeys(Database db) async {
    final rows = await db.query(
      _table,
      columns: ['id', 'userId', 'secretKey'],
      where: 'wrappedKey IS NULL',
    );
    final byUser = <int, List<Map<String, Object?>>>{};
    for (final row in rows) {
      // Without a usable key there is nothing to protect; leave it alone.
      if (_rawKey(row['secretKey']) == null) continue;
      byUser.putIfAbsent(row['userId'] as int, () => []).add(row);
    }

    for (final MapEntry(key: userId, value: rows) in byUser.entries) {
      final ring = await _readOrCreate(db, userId);
      await _replaceKeys(db, [
        for (final row in rows)
          _KeyChange(
            id: row['id'] as int,
            where: 'secretKey = ? AND wrappedKey IS NULL',
            was: row['secretKey'] as String,
            wrapped: await _wrapVerified(
              ring,
              userId,
              _rawKey(row['secretKey'])!,
            ),
          ),
      ]);
    }
    return byUser.isNotEmpty;
  }

  Future<void> _dropRetiredKeys(Database db, int userId) async {
    var ring = await _read(userId);
    if (ring == null || ring.keys.length == 1) return;
    ring = await _readSettled(userId);
    if (ring == null) return;
    await _rewrap(db, userId, ring);
    final left = await _wrappedVersions(db, userId);
    await _save(
      userId,
      _KeyRing(ring.current, {
        for (final MapEntry(:key, :value) in ring.keys.entries)
          if (key == ring.current || left.contains(key)) key: value,
      }),
    );
  }

  /// Moves the keys of all notes to the current account key.
  Future<void> _rewrap(Database db, int userId, _KeyRing ring) async {
    final rows = await db.query(
      _table,
      columns: ['id', 'wrappedKey'],
      where: 'userId = ? AND wrappedKey IS NOT NULL',
      whereArgs: [userId],
    );
    final changes = <_KeyChange>[];
    for (final row in rows) {
      final was = row['wrappedKey'] as String;
      if (_versionOf(was) == ring.current) continue;
      final List<int> noteKey;
      try {
        noteKey = await _unwrap(ring, userId, was);
      } on NoteKeyUnavailableException {
        continue; // already lost before this change
      }
      changes.add(
        _KeyChange(
          id: row['id'] as int,
          where: 'wrappedKey = ?',
          was: was,
          wrapped: await _wrapVerified(ring, userId, noteKey),
        ),
      );
    }
    await _replaceKeys(db, changes);
  }

  // A row that changed since it was read is left as it is.
  Future<void> _replaceKeys(Database db, List<_KeyChange> changes) async {
    if (changes.isEmpty) return;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final change in changes) {
        batch.update(
          _table,
          {'wrappedKey': change.wrapped, 'secretKey': _blankKey},
          where: 'id = ? AND ${change.where}',
          whereArgs: [change.id, change.was],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Wraps a key whose only other copy is about to be removed.
  Future<String> _wrapVerified(
    _KeyRing ring,
    int userId,
    List<int> noteKey,
  ) async {
    final wrapped = await _wrap(ring, userId, noteKey);
    if (!listEquals(await _unwrap(ring, userId, wrapped), noteKey)) {
      throw CryptoException(
        'Wrapped note key does not match',
        null,
        'crypto.note_key_mismatch',
      );
    }
    return wrapped;
  }

  Future<String> _wrap(_KeyRing ring, int userId, List<int> noteKey) async {
    final box = await _cipher.encrypt(
      noteKey,
      secretKey: SecretKey(ring.currentKey),
      aad: _aad(userId),
    );
    return [
      _format,
      ring.current,
      base64Encode(box.nonce),
      base64Encode(box.cipherText),
      base64Encode(box.mac.bytes),
    ].join('.');
  }

  Future<List<int>> _unwrap(_KeyRing? ring, int userId, String wrapped) async {
    final key = ring?.keys[_versionOf(wrapped)];
    if (key == null) throw NoteKeyUnavailableException();
    try {
      final parts = wrapped.split('.');
      return await _cipher.decrypt(
        SecretBox(
          base64Decode(parts[3]),
          nonce: base64Decode(parts[2]),
          mac: Mac(base64Decode(parts[4])),
        ),
        secretKey: SecretKey(key),
        aad: _aad(userId),
      );
    } catch (e) {
      throw NoteKeyUnavailableException(e);
    }
  }

  static List<int> _aad(int userId) =>
      utf8.encode('cotton.note-key.v1|user:$userId');

  static int? _versionOf(String wrapped) {
    final parts = wrapped.split('.');
    if (parts.length != 5 || parts[0] != _format) return null;
    return int.tryParse(parts[1]);
  }

  static List<int>? _rawKey(Object? stored) {
    if (stored is! String) return null;
    try {
      final key = List<int>.from(jsonDecode(stored) as List);
      return key.isEmpty ? null : key;
    } catch (_) {
      return null;
    }
  }

  static List<int> _randomKey() =>
      List.of(SecretKeyData.random(length: _keyLength).bytes);

  Future<_KeyRing> _readOrCreate(DatabaseExecutor db, int userId) async {
    final existing = await _read(userId) ?? await _readSettled(userId);
    if (existing != null) return existing;
    // Notes wrapped with a key that is gone stay unreadable. A version they do
    // not use keeps that recognizable, so sync can fetch them again.
    final lost = await _wrappedVersions(db, userId);
    final version = lost.isEmpty ? 1 : lost.reduce(max) + 1;
    final ring = _KeyRing(version, {version: _randomKey()});
    await _save(userId, ring);
    return ring;
  }

  Future<Set<int>> _wrappedVersions(DatabaseExecutor db, int userId) async {
    final rows = await db.query(
      _table,
      columns: ['wrappedKey'],
      where: 'userId = ? AND wrappedKey IS NOT NULL',
      whereArgs: [userId],
    );
    return {
      for (final row in rows) ?_versionOf(row['wrappedKey'] as String),
    };
  }

  /// For a decision to replace the stored account key, which must not miss one
  /// that another tab has just saved.
  Future<_KeyRing?> _readSettled(int userId) async {
    await _tabLock.settle();
    return _read(userId);
  }

  /// Null only when there is no account key; a failing storage throws.
  Future<_KeyRing?> _read(int userId) async {
    final _KeyRing? ring;
    try {
      final stored = await _storage.read(storageKey(userId));
      ring = stored == null ? null : _KeyRing.decode(stored);
    } catch (e) {
      throw StorageException(
        'Account key could not be read',
        e,
        'storage.account_key_read_failed',
      );
    }
    if (ring == null) {
      _opened.remove(userId);
    } else {
      _opened[userId] = ring;
    }
    return ring;
  }

  /// Returns only after the stored value was read back.
  Future<void> _save(int userId, _KeyRing ring) async {
    final encoded = ring.encode();
    var saved = false;
    try {
      saved =
          await _storage.save(storageKey(userId), encoded) &&
          await _storage.read(storageKey(userId)) == encoded;
    } catch (_) {
      // Reported below.
    }
    if (!saved) {
      throw StorageException(
        'Account key could not be saved',
        null,
        'storage.account_key_save_failed',
      );
    }
    _opened[userId] = ring;
  }
}

Future<void> _bestEffort(Future<Object?> Function() action) async {
  try {
    await action();
  } catch (e) {
    debugPrint('[NoteKeyVault] ${e.runtimeType}');
  }
}

class _KeyRing {
  const _KeyRing(this.current, this.keys);

  final int current;
  final Map<int, List<int>> keys;

  List<int> get currentKey => keys[current]!;

  String encode() => jsonEncode({
    'current': current,
    'keys': {
      for (final MapEntry(:key, :value) in keys.entries)
        '$key': base64Encode(value),
    },
  });

  static _KeyRing decode(String stored) {
    final json = jsonDecode(stored) as Map<String, dynamic>;
    final ring = _KeyRing(json['current'] as int, {
      for (final MapEntry(:key, :value)
          in (json['keys'] as Map<String, dynamic>).entries)
        int.parse(key): base64Decode(value as String),
    });
    if (ring.keys[ring.current]?.length != NoteKeyVault._keyLength) {
      throw const FormatException('Invalid account key');
    }
    return ring;
  }
}

class _KeyChange {
  const _KeyChange({
    required this.id,
    required this.where,
    required this.was,
    required this.wrapped,
  });

  final int id;
  final String where;
  final String was;
  final String wrapped;
}
