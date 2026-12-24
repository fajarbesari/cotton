import 'dart:convert';
import 'dart:developer' as dev;

import 'package:crypnote/core/utils/codecrypt.dart';
import 'package:cryptography/cryptography.dart';

import '../core/exceptions/crypnote_exception.dart';
import '../core/locator_service.dart';
import '../features/crypnote/domain/entities/crypnote.dart';
import '../features/crypnote/domain/entities/encryptbox.dart';
import '../services/encryptor_service.dart';
import '../services/sqflite_service.dart';

class CrypnoteRepository {
  final SqfliteService _sqfliteService = locator<SqfliteService>();
  final EncryptorService _encryptor = locator<EncryptorService>();

  Cipher get cipher => _encryptor.algorithm;
  List<int>? get modifiedSecretKey => _encryptor.modifiedKey;

  Future<List<Crypnote>> getById(int userId) async {
    final records = await _sqfliteService.take(
      SqfliteService.databaseCrypnoteTableName,
      where: 'userId = ?',
      whereArgs: [userId],
    );

    final encryptboxes = records
        .map((e) => EncryptBoxDbX.fromDbMap(e))
        .where((e) => e.deletedAt == null)
        .toList();

    final crypnotes = <Crypnote>[];
    var skipped = 0;
    for (final box in encryptboxes) {
      try {
        final decrypted = await _encryptor.decrypt(box);
        final decoded = jsonDecode(decrypted);
        if (decoded is! Map<String, dynamic>) {
          skipped++;
          continue;
        }
        crypnotes.add(_decodeCrypnote(decoded));
      } catch (_) {
        skipped++;
        // Skip corrupted/undecryptable entries instead of failing the whole collection.
      }
    }
    if (skipped > 0) {
      dev.log('Skipped  undecryptable/corrupted record(s) for userId=', name: 'CrypnoteRepository');
    }

    return crypnotes;
  }

  Future<EncryptBox> updateById(int encryptBoxId, Crypnote updatedCrypnote) async {
    try {
      final records = await _sqfliteService.take(
        SqfliteService.databaseCrypnoteTableName,
        where: 'id = ?',
        whereArgs: [encryptBoxId],
        limit: 1,
      );

      final find = EncryptBoxDbX.fromDbMap(
        records.singleWhere((e) => e['id'] == encryptBoxId),
      );

      final crypnoteString = jsonEncode(updatedCrypnote.toJson());
      final encryption = await _encryptor.encrypt(crypnoteString);
      final modifiedKey = _encryptor.modifiedKey;
      if (modifiedKey == null) {
        throw CryptoException('Missing derived encryption key', null, 'crypto.missing_derived_key');
      }

      final updatedEncryptBox = find.copyWith(
        algorithm: _encryptor.algorithm.name,
        cipherText: encryption.cipherText,
        nonce: encryption.nonce,
        mac: encryption.mac.bytes,
        secretKey: modifiedKey,
      );

      final result = await _sqfliteService.update(
        databaseTableName: SqfliteService.databaseCrypnoteTableName,
        updatedValue: updatedEncryptBox.toDbMap(),
      );

      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CrypnoteException) rethrow;
      throw StorageException('Encryptbox with id $encryptBoxId could not be updated', e, 'storage.encryptbox_update_failed');
    }
  }

  Future<EncryptBox> encryption(
    Crypnote crypnote,
    DateTime? scheduleAt, {
    bool reminderEnabled = true,
  }) async {
    try {
      final crypnoteString = jsonEncode(crypnote.toJson());
      final secretBox = await _encryptor.encrypt(crypnoteString);
      final modifiedKey = _encryptor.modifiedKey;
      if (modifiedKey == null) {
        throw CryptoException('Missing derived encryption key', null, 'crypto.missing_derived_key');
      }

      final codecrypt = CodecryptHelper.generate(crypnote.body.length);

      final encryptBox = EncryptBox(
        algorithm: cipher.name,
        userId: crypnote.userId,
        codecrypt: codecrypt,
        cipherText: secretBox.cipherText,
        nonce: secretBox.nonce,
        mac: secretBox.mac.bytes,
        secretKey: modifiedKey,
        scheduleAt: scheduleAt,
        reminderEnabled: scheduleAt == null ? false : reminderEnabled,
      );

      final result = await _sqfliteService.insert(
        SqfliteService.databaseCrypnoteTableName,
        encryptBox.toDbMap(),
      );
      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CrypnoteException) rethrow;
      throw StorageException('Failed to encrypt and store crypnote', e, 'storage.encryptbox_insert_failed');
    }
  }

  Crypnote _decodeCrypnote(Map<String, dynamic> map) {
    // Supports both Freezed JSON and legacy/db-map shapes.
    try {
      return Crypnote.fromJson(map);
    } catch (_) {
      return CrypnoteDbX.fromDbMap(map);
    }
  }
}

