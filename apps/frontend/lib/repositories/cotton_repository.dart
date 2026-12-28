import 'dart:convert';
import 'dart:developer' as dev;

import 'package:cotton/core/utils/codecrypt.dart';

import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import '../features/cotton/domain/entities/cotton.dart';
import '../features/cotton/domain/entities/encryptbox.dart';
import '../services/encryptor_service.dart';
import '../services/sqflite_service.dart';

class CottonRepository {
  final SqfliteService _sqfliteService = locator<SqfliteService>();
  final EncryptorService _encryptor = locator<EncryptorService>();

  Future<List<Cotton>> getById(int userId) async {
    final records = await _sqfliteService.take(
      SqfliteService.databasecottonTableName,
      where: 'userId = ?',
      whereArgs: [userId],
    );

    final encryptboxes = records
        .map((e) => EncryptBoxDbX.fromDbMap(e))
        .where((e) => e.deletedAt == null)
        .toList();

    final cottons = <Cotton>[];
    var skipped = 0;
    for (final box in encryptboxes) {
      try {
        final decrypted = await _encryptor.decrypt(box);
        final decoded = jsonDecode(decrypted);
        if (decoded is! Map<String, dynamic>) {
          skipped++;
          continue;
        }
        cottons.add(_decodecotton(decoded));
      } catch (_) {
        skipped++;
        // Skip corrupted/undecryptable entries instead of failing the whole collection.
      }
    }
    if (skipped > 0) {
      dev.log('Skipped  undecryptable/corrupted record(s) for userId=', name: 'CottonRepository');
    }

    return cottons;
  }

  Future<EncryptBox> updateById(int encryptBoxId, Cotton updatedcotton) async {
    try {
      final records = await _sqfliteService.take(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [encryptBoxId],
        limit: 1,
      );

      final find = EncryptBoxDbX.fromDbMap(
        records.singleWhere((e) => e['id'] == encryptBoxId),
      );

      final cottonString = jsonEncode(updatedcotton.toJson());
      final encrypted = await _encryptor.encrypt(
        cottonString,
        userId: find.userId,
      );

      final updatedEncryptBox = find.copyWith(
        algorithm: encrypted.algorithm,
        cipherText: encrypted.box.cipherText,
        nonce: encrypted.box.nonce,
        mac: encrypted.box.mac.bytes,
        secretKey: const [],
        wrappedKey: encrypted.wrappedKey,
      );

      final map = updatedEncryptBox.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final result = await _sqfliteService.update(
        databaseTableName: SqfliteService.databasecottonTableName,
        updatedValue: map,
      );

      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Encryptbox with id $encryptBoxId could not be updated', e, 'storage.encryptbox_update_failed');
    }
  }

  Future<EncryptBox> encryption(
    Cotton cotton,
    DateTime? scheduleAt, {
    bool reminderEnabled = true,
  }) async {
    try {
      final cottonString = jsonEncode(cotton.toJson());
      final encrypted = await _encryptor.encrypt(
        cottonString,
        userId: cotton.userId,
      );

      final codecrypt = CodecryptHelper.generate(cotton.body.length);

      final encryptBox = EncryptBox(
        algorithm: encrypted.algorithm,
        userId: cotton.userId,
        codecrypt: codecrypt,
        cipherText: encrypted.box.cipherText,
        nonce: encrypted.box.nonce,
        mac: encrypted.box.mac.bytes,
        wrappedKey: encrypted.wrappedKey,
        scheduleAt: scheduleAt,
        reminderEnabled: scheduleAt == null ? false : reminderEnabled,
      );

      final map = encryptBox.toDbMap();
      map['updatedAt'] = DateTime.now().toUtc().toIso8601String();
      final result = await _sqfliteService.insert(
        SqfliteService.databasecottonTableName,
        map,
      );
      return EncryptBoxDbX.fromDbMap(result);
    } catch (e) {
      if (e is CottonException) rethrow;
      throw StorageException('Failed to encrypt and store cotton', e, 'storage.encryptbox_insert_failed');
    }
  }

  Cotton _decodecotton(Map<String, dynamic> map) {
    // Supports both Freezed JSON and legacy/db-map shapes.
    try {
      return Cotton.fromJson(map);
    } catch (_) {
      return CottonDbX.fromDbMap(map);
    }
  }
}

