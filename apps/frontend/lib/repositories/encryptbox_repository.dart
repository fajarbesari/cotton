import 'dart:convert';

import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:sqflite/sqflite.dart';

import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import '../core/utils/utc_date.dart';
import '../features/cotton/domain/entities/encryptbox.dart';
import '../services/sqflite_service.dart';

class EncryptBoxRepository {
  final SqfliteService _sqfliteService = locator<SqfliteService>();
  final EncryptorService _encryptorService = locator<EncryptorService>();

  static const _entityEncryptBox = 'encryptbox';
  static const _opDestroy = 'destroy';

  /// A time for a change to [row] that is later than the previous change, also
  /// when that was made by a device whose clock runs ahead of this one.
  static DateTime _nextChange(Map<String, dynamic> row) {
    final now = DateTime.now().toUtc();
    final updatedAt = row['updatedAt'];
    final last = updatedAt is String ? DateTime.tryParse(updatedAt) : null;
    return last == null || now.isAfter(last)
        ? now
        : last.toUtc().add(_justAfter);
  }

  /// Orders `deletedAt` and `updatedAt`, which tells other devices whether a
  /// note is in the recycle bin (deletedAt is later) or was deleted forever
  /// (updatedAt is later).
  static const _justAfter = Duration(milliseconds: 1);

  Future<List<EncryptBox>> get(int userId) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databasecottonTableName,
        where: 'userId = ?',
        whereArgs: [userId],
      );

      return record
          .map((e) => EncryptBoxDbX.fromDbMap(e))
          .where((e) => e.deletedAt == null)
          .toList();
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Could not get encryptbox with user id $userId', e, 'storage.encryptbox_get_failed');
    }
  }

  Future<List<EncryptBox>> recycle(int userId) async {
    try {
      final db = await _sqfliteService.initialize();
      // Hide items that have a pending destroy outbox (tombstone queued for
      // cross-device propagation but not yet ACKed/purged). This prevents
      // "destroy forever" items from reappearing offline.
      final records = await db.rawQuery('''
        SELECT e.* FROM ${SqfliteService.databasecottonTableName} e
        WHERE e.userId = ?
          AND e.deletedAt IS NOT NULL
          AND NOT EXISTS (
            SELECT 1 FROM ${SqfliteService.databaseSyncOutboxTableName} o
            WHERE o.entity = ?
              AND o.op = ?
              AND o.local_id = e.id
          )
        ORDER BY e.deletedAt DESC
      ''', [userId, _entityEncryptBox, _opDestroy]);

      return records.map((e) => EncryptBoxDbX.fromDbMap(e)).toList();
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Could not get deleted encryptbox with user id $userId', e, 'storage.recycle_get_failed');
    }
  }

  Future<EncryptBox?> restoreById(int id) async {
    final db = await _sqfliteService.initialize();
    return db.transaction<EncryptBox?>((txn) async {
      final records = await txn.query(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      final find = records.where((e) => e['id'] == id).toList();
      if (find.isEmpty) return null;

      final now = _nextChange(find.first).toIso8601String();
      final maybeRestored = EncryptBoxDbX.fromDbMap(find.first).copyWith(deletedAt: null);
      final map = maybeRestored.toDbMap();
      map['updatedAt'] = now;
      await txn.update(
        SqfliteService.databasecottonTableName,
        map,
        where: 'id = ?',
        whereArgs: [id],
      );

      // Cancel any pending destroy tombstone outbox so a stale tombstone
      // cannot win over this newer restore (LWW).
      await txn.delete(
        SqfliteService.databaseSyncOutboxTableName,
        where: 'entity = ? AND op = ? AND local_id = ?',
        whereArgs: [_entityEncryptBox, _opDestroy, id],
      );

      final restoredRows = await txn.query(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (restoredRows.isEmpty) return null;
      return EncryptBoxDbX.fromDbMap(restoredRows.first);
    });
  }

  Future<EncryptBox> getById(int encryptBoxId) async {
    final record = await _sqfliteService.take(
      SqfliteService.databasecottonTableName,
      where: 'id = ?',
      whereArgs: [encryptBoxId],
      limit: 1,
    );

    final match = record.where((e) => e['id'] == encryptBoxId).toList();
    if (match.isEmpty) {
      throw StorageException('Encryptbox with id $encryptBoxId not found', null, 'storage.encryptbox_not_found');
    }
    return EncryptBoxDbX.fromDbMap(match.first);
  }

  Future<EncryptBox?> deleteById(int id) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      final find = record.where((e) => e['id'] == id).toList();
      if (find.isEmpty) return null;

      final now = _nextChange(find.first);
      final deleted = EncryptBoxDbX.fromDbMap(
        find.first,
      ).copyWith(deletedAt: now.add(_justAfter));
      final map = deleted.toDbMap();
      map['updatedAt'] = now.toIso8601String();
      final deletedEncryptbox = await _sqfliteService.update(
        databaseTableName: SqfliteService.databasecottonTableName,
        updatedValue: map,
      );

      // If a destroy outbox existed for any reason, cancel it (this is a
      // soft-delete/tombstone-for-recycle state, not a permanent destroy).
      final db = await _sqfliteService.initialize();
      await db.delete(
        SqfliteService.databaseSyncOutboxTableName,
        where: 'entity = ? AND op = ? AND local_id = ?',
        whereArgs: [_entityEncryptBox, _opDestroy, id],
      );

      return EncryptBoxDbX.fromDbMap(deletedEncryptbox);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Could not delete encryptbox with id $id', e, 'storage.encryptbox_delete_failed');
    }
  }

  /// Two-phase permanent destroy:
  /// 1) mark local row as tombstoned (deletedAt+updatedAt) and enqueue a durable
  ///    outbox entry atomically.
  /// 2) caller triggers sync; physical purge happens only after server ACK.
  ///
  /// Safe offline: outbox is durable and row is not physically removed.
  Future<EncryptBox?> tombstoneAndEnqueueDestroy(int id) async {
    try {
      final db = await _sqfliteService.initialize();
      return await db.transaction<EncryptBox?>((txn) async {
        final rows = await txn.query(
          SqfliteService.databasecottonTableName,
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) {
          // Row may already be purged locally; ensure no stale outbox remains.
          await txn.delete(
            SqfliteService.databaseSyncOutboxTableName,
            where: 'entity = ? AND op = ? AND local_id = ?',
            whereArgs: [_entityEncryptBox, _opDestroy, id],
          );
          return null;
        }

        final existing = rows.first;
        var now = _nextChange(existing);
        final existingDeletedAt = existing['deletedAt'];
        final String deletedAtIso;
        if (existingDeletedAt is String && existingDeletedAt.isNotEmpty) {
          deletedAtIso = existingDeletedAt;
          final inBinSince = DateTime.parse(existingDeletedAt);
          if (!now.isAfter(inBinSince)) now = inBinSince.toUtc().add(_justAfter);
        } else {
          deletedAtIso = now.toIso8601String();
          now = now.add(_justAfter);
        }
        final nowIso = now.toIso8601String();

        // Mark tombstoned + bump updatedAt so this delete wins via LWW.
        final updated = Map<String, dynamic>.from(existing);
        updated['deletedAt'] = deletedAtIso;
        updated['updatedAt'] = nowIso;
        await txn.update(
          SqfliteService.databasecottonTableName,
          updated,
          where: 'id = ?',
          whereArgs: [id],
        );

        // Sync fills in the real remote ID when it pushes this entry.
        final payload = _cipherPayloadFromRow(updated, updatedAtIso: nowIso, deletedAtIso: deletedAtIso);

        await txn.insert(
          SqfliteService.databaseSyncOutboxTableName,
          {
            'entity': _entityEncryptBox,
            'local_id': id,
            'remote_id': 'local:$id',
            'op': _opDestroy,
            'updated_at': nowIso,
            'deleted_at': deletedAtIso,
            'payload_json': jsonEncode(payload),
            'attempt_count': 0,
            'last_error': null,
            'last_attempt_at': null,
            'created_at': nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        final outRows = await txn.query(
          SqfliteService.databasecottonTableName,
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (outRows.isEmpty) return null;
        return EncryptBoxDbX.fromDbMap(outRows.first);
      });
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Encryptbox with id $id could not be destroyed', e, 'storage.encryptbox_destroy_failed');
    }
  }

  /// Physical local purge. ONLY call after server ACK/conflict-tombstone proof.
  Future<int> purgeById(int id) async {
    try {
      final db = await _sqfliteService.initialize();
      return await db.transaction<int>((txn) async {
        final count = await txn.delete(
          SqfliteService.databasecottonTableName,
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.delete(
          SqfliteService.databaseSyncOutboxTableName,
          where: 'entity = ? AND op = ? AND local_id = ?',
          whereArgs: [_entityEncryptBox, _opDestroy, id],
        );
        return count;
      });
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Encryptbox with id $id could not be purged', e, 'storage.encryptbox_destroy_failed');
    }
  }

  /// Legacy name kept for callers; now performs two-phase tombstone+enqueue.
  /// Physical purge is performed by sync after ACK.
  Future<int> destroyById(int id) async {
    final tombstoned = await tombstoneAndEnqueueDestroy(id);
    return tombstoned?.id ?? 0;
  }

  Map<String, dynamic> _cipherPayloadFromRow(
    Map<String, dynamic> row, {
    required String updatedAtIso,
    required String deletedAtIso,
  }) {
    // Ciphertext-only payload. NEVER includes secretKey/plaintext/PIN.
    return <String, dynamic>{
      'algorithm': row['algorithm'],
      'codecrypt': row['codecrypt'],
      'cipherText': _decodeBytes(row['cipherText']),
      'nonce': _decodeBytes(row['nonce']),
      'mac': _decodeBytes(row['mac']),
      'latestDecryptionAt': utcDate(row['latestDecryptionAt']),
      'scheduleAt': utcDate(row['scheduleAt']),
      'deletedAt': deletedAtIso,
      'reminderEnabled': (row['reminderEnabled'] as int?) != 0,
      'updatedAt': updatedAtIso,
    };
  }

  static List<int> _decodeBytes(dynamic value) {
    if (value is List) {
      return value.cast<num>().map((e) => e.toInt()).toList();
    }
    if (value is String) {
      final decoded = jsonDecode(value);
      if (decoded is List) {
        return decoded.cast<num>().map((e) => e.toInt()).toList();
      }
    }
    throw StateError('Invalid byte field in local encryptbox row');
  }

  Future<EncryptBox> insert(String databaseTableName, EncryptBox value) async {
    try {
      final map = value.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final record = await _sqfliteService.insert(databaseTableName, map);
      return EncryptBoxDbX.fromDbMap(record);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Encryptbox could not be inserted', e, 'storage.encryptbox_insert_failed');
    }
  }

  Future<Cotton> decryptById(int encryptBoxId) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [encryptBoxId],
        limit: 1,
      );

      final match = record.where((e) => e['id'] == encryptBoxId).toList();
      if (match.isEmpty) {
        throw StorageException('Encryptbox with id $encryptBoxId not found', null, 'storage.encryptbox_not_found');
      }

      final decrypted = await _encryptorService.decrypt(EncryptBoxDbX.fromDbMap(match.first));
      final decoded = jsonDecode(decrypted);
      if (decoded is! Map<String, dynamic>) {
        throw CryptoException('Decrypted payload is invalid', null, 'crypto.invalid_payload');
      }

      try {
        return Cotton.fromJson(decoded);
      } catch (_) {
        return CottonDbX.fromDbMap(decoded);
      }
    } catch (e) {
      if (e is CottonException) rethrow;
      throw CryptoException('Failed to decrypt encryptbox $encryptBoxId', e, 'crypto.decrypt_failed');
    }
  }

  Future<EncryptBox> updateById(int encryptBoxId, EncryptBox updatedEncryptBox) async {
    try {
      final existing = await getById(encryptBoxId);
      final updated = existing.copyWith(
        algorithm: updatedEncryptBox.algorithm,
        cipherText: updatedEncryptBox.cipherText,
        nonce: updatedEncryptBox.nonce,
        mac: updatedEncryptBox.mac,
        secretKey: updatedEncryptBox.secretKey,
        wrappedKey: updatedEncryptBox.wrappedKey,
        latestDecryptionAt: updatedEncryptBox.latestDecryptionAt,
        scheduleAt: updatedEncryptBox.scheduleAt,
        deletedAt: updatedEncryptBox.deletedAt,
      );

      final map = updated.toDbMap();
      final nowIso = DateTime.now().toUtc().toIso8601String();
      map['updatedAt'] = nowIso;
      final result = await _sqfliteService.update(
        databaseTableName: SqfliteService.databasecottonTableName,
        updatedValue: map,
      );

      // If this update represents a restore (deletedAt cleared), cancel any
      // pending destroy outbox so the restore can win via LWW.
      if (updated.deletedAt == null) {
        final db = await _sqfliteService.initialize();
        await db.delete(
          SqfliteService.databaseSyncOutboxTableName,
          where: 'entity = ? AND op = ? AND local_id = ?',
          whereArgs: [_entityEncryptBox, _opDestroy, encryptBoxId],
        );
      }

      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Failed to update encryptbox $encryptBoxId', e, 'storage.encryptbox_update_failed');
    }
  }
}
