import 'dart:convert';

import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/services/encryptor_service.dart';

import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import '../features/cotton/domain/entities/encryptbox.dart';
import '../services/sqflite_service.dart';

class EncryptBoxRepository {
  final SqfliteService _sqfliteService = locator<SqfliteService>();
  final EncryptorService _encryptorService = locator<EncryptorService>();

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
      if (e is cottonException) rethrow;
      throw StorageException('Could not get encryptbox with user id $userId', e, 'storage.encryptbox_get_failed');
    }
  }

  Future<List<EncryptBox>> recycle(int userId) async {
    try {
      final records = await _sqfliteService.take(
        SqfliteService.databasecottonTableName,
        where: 'userId = ?',
        whereArgs: [userId],
      );

      return records
          .map((e) => EncryptBoxDbX.fromDbMap(e))
          .where((r) => r.deletedAt != null)
          .toList();
    } catch (e) {
      if (e is cottonException) rethrow;
      throw StorageException('Could not get deleted encryptbox with user id $userId', e, 'storage.recycle_get_failed');
    }
  }

  Future<EncryptBox?> restoreById(int id) async {
    final records = await _sqfliteService.take(
      SqfliteService.databasecottonTableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    final find = records.where((e) => e['id'] == id).toList();
    if (find.isEmpty) return null;

    final maybeRestored = EncryptBoxDbX.fromDbMap(find.first).copyWith(deletedAt: null);
    final map = maybeRestored.toDbMap();
    map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    final restored = await _sqfliteService.update(
      databaseTableName: SqfliteService.databasecottonTableName,
      updatedValue: map,
    );

    return EncryptBoxDbX.fromDbMap(restored);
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

      final deleted = EncryptBoxDbX.fromDbMap(find.first).copyWith(deletedAt: DateTime.now().toUtc());
      final map = deleted.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final deletedEncryptbox = await _sqfliteService.update(
        databaseTableName: SqfliteService.databasecottonTableName,
        updatedValue: map,
      );

      return EncryptBoxDbX.fromDbMap(deletedEncryptbox);
    } catch (e) {
      if (e is cottonException) rethrow;
      throw StorageException('Could not delete encryptbox with id $id', e, 'storage.encryptbox_delete_failed');
    }
  }

  Future<int> destroyById(int id) async {
    try {
      return await _sqfliteService.delete(
        SqfliteService.databasecottonTableName,
        id,
      );
    } catch (e) {
      if (e is cottonException) rethrow;
      throw StorageException('Encryptbox with id $id could not be destroyed', e, 'storage.encryptbox_destroy_failed');
    }
  }

  Future<EncryptBox> insert(String databaseTableName, EncryptBox value) async {
    try {
      final map = value.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final record = await _sqfliteService.insert(databaseTableName, map);
      return EncryptBoxDbX.fromDbMap(record);
    } catch (e) {
      if (e is cottonException) rethrow;
      throw StorageException('Encryptbox could not be inserted', e, 'storage.encryptbox_insert_failed');
    }
  }

  Future<cotton> decryptById(int encryptBoxId) async {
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
        return cotton.fromJson(decoded);
      } catch (_) {
        return cottonDbX.fromDbMap(decoded);
      }
    } catch (e) {
      if (e is cottonException) rethrow;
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
        latestDecryptionAt: updatedEncryptBox.latestDecryptionAt,
        scheduleAt: updatedEncryptBox.scheduleAt,
        deletedAt: updatedEncryptBox.deletedAt,
      );

      final map = updated.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final result = await _sqfliteService.update(
        databaseTableName: SqfliteService.databasecottonTableName,
        updatedValue: map,
      );

      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is cottonException) rethrow;
      throw StorageException('Failed to update encryptbox $encryptBoxId', e, 'storage.encryptbox_update_failed');
    }
  }
}
