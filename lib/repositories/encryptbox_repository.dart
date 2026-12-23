import 'dart:convert';

import 'package:crypnote/features/crypnote/domain/entities/crypnote.dart';
import 'package:crypnote/services/encryptor_service.dart';

import '../core/exceptions/crypnote_exception.dart';
import '../core/locator_service.dart';
import '../features/crypnote/domain/entities/encryptbox.dart';
import '../services/sqflite_service.dart';

class EncryptBoxRepository {
  final SqfliteService _sqfliteService = locator<SqfliteService>();
  final EncryptorService _encryptorService = locator<EncryptorService>();

  Future<List<EncryptBox>> get(int userId) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databaseCrypnoteTableName,
        where: 'userId = ?',
        whereArgs: [userId],
      );

      return record
          .map((e) => EncryptBoxDbX.fromDbMap(e))
          .where((e) => e.deletedAt == null)
          .toList();
    } catch (e) {
      throw CrypnoteException('Could not get encryptbox with user id $userId', e);
    }
  }

  Future<List<EncryptBox>> recycle(int userId) async {
    try {
      final records = await _sqfliteService.take(
        SqfliteService.databaseCrypnoteTableName,
        where: 'userId = ?',
        whereArgs: [userId],
      );

      return records
          .map((e) => EncryptBoxDbX.fromDbMap(e))
          .where((r) => r.deletedAt != null)
          .toList();
    } catch (e) {
      throw CrypnoteException('Could not get deleted encryptbox with user id $userId', e);
    }
  }

  Future<EncryptBox?> restoreById(int id) async {
    final records = await _sqfliteService.take(
      SqfliteService.databaseCrypnoteTableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    final find = records.where((e) => e['id'] == id).toList();
    if (find.isEmpty) return null;

    final maybeRestored = EncryptBoxDbX.fromDbMap(find.first).copyWith(deletedAt: null);
    final restored = await _sqfliteService.update(
      databaseTableName: SqfliteService.databaseCrypnoteTableName,
      updatedValue: maybeRestored.toDbMap(),
    );

    return EncryptBoxDbX.fromDbMap(restored);
  }

  Future<EncryptBox> getById(int encryptBoxId) async {
    final record = await _sqfliteService.take(
      SqfliteService.databaseCrypnoteTableName,
      where: 'id = ?',
      whereArgs: [encryptBoxId],
      limit: 1,
    );

    final match = record.where((e) => e['id'] == encryptBoxId).toList();
    if (match.isEmpty) {
      throw CrypnoteException('Encryptbox with id $encryptBoxId not found');
    }
    return EncryptBoxDbX.fromDbMap(match.first);
  }

  Future<EncryptBox?> deleteById(int id) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databaseCrypnoteTableName,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      final find = record.where((e) => e['id'] == id).toList();
      if (find.isEmpty) return null;

      final deleted = EncryptBoxDbX.fromDbMap(find.first).copyWith(deletedAt: DateTime.now());
      final deletedEncryptbox = await _sqfliteService.update(
        databaseTableName: SqfliteService.databaseCrypnoteTableName,
        updatedValue: deleted.toDbMap(),
      );

      return EncryptBoxDbX.fromDbMap(deletedEncryptbox);
    } catch (e) {
      if (e is CrypnoteException) rethrow;
      throw CrypnoteException('Could not delete encryptbox with id $id', e);
    }
  }

  Future<int> destroyById(int id) async {
    try {
      return await _sqfliteService.delete(
        SqfliteService.databaseCrypnoteTableName,
        id,
      );
    } catch (e) {
      throw CrypnoteException('EncrypBox with id $id could not be destroyed', e);
    }
  }

  Future<EncryptBox> insert(String databaseTableName, EncryptBox value) async {
    try {
      final record = await _sqfliteService.insert(databaseTableName, value.toDbMap());
      return EncryptBoxDbX.fromDbMap(record);
    } catch (e) {
      throw CrypnoteException('Encryptbox could not be inserted', e);
    }
  }

  Future<Crypnote> decryptById(int encryptBoxId) async {
    try {
      final record = await _sqfliteService.take(
        SqfliteService.databaseCrypnoteTableName,
        where: 'id = ?',
        whereArgs: [encryptBoxId],
        limit: 1,
      );

      final match = record.where((e) => e['id'] == encryptBoxId).toList();
      if (match.isEmpty) {
        throw CrypnoteException('Encryptbox with id $encryptBoxId not found');
      }

      final decrypted = await _encryptorService.decrypt(EncryptBoxDbX.fromDbMap(match.first));
      final decoded = jsonDecode(decrypted);
      if (decoded is! Map<String, dynamic>) {
        throw CrypnoteException('Decrypted payload is invalid');
      }

      try {
        return Crypnote.fromJson(decoded);
      } catch (_) {
        return CrypnoteDbX.fromDbMap(decoded);
      }
    } catch (e) {
      if (e is CrypnoteException) rethrow;
      throw CrypnoteException('Failed to decrypt encryptbox $encryptBoxId', e);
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

      final result = await _sqfliteService.update(
        databaseTableName: SqfliteService.databaseCrypnoteTableName,
        updatedValue: updated.toDbMap(),
      );

      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CrypnoteException) rethrow;
      throw CrypnoteException('Failed to update encryptbox $encryptBoxId', e);
    }
  }
}
