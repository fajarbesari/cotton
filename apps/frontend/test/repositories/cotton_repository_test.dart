import 'dart:convert';

import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid_value.dart';

class FakeSqfliteService implements SqfliteService {
  final List<Map<String, dynamic>> encryptboxRows = [];

  @override
  Future<List<Map<String, dynamic>>> take(
    String databaseTableName, {
    String? where,
    List<Object?>? whereArgs,
    int? limit,
  }) async {
    if (databaseTableName != SqfliteService.databasecottonTableName) return [];
    var rows = List<Map<String, dynamic>>.from(encryptboxRows);
    if (where == 'userId = ?' && whereArgs != null && whereArgs.isNotEmpty) {
      rows = rows.where((r) => r['userId'] == whereArgs.first).toList();
    }
    if (where == 'id = ?' && whereArgs != null && whereArgs.isNotEmpty) {
      rows = rows.where((r) => r['id'] == whereArgs.first).toList();
    }
    if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
    return rows;
  }

  @override
  Future<Map<String, dynamic>> insert(String databaseTableName, Map<String, dynamic> value) async {
    final row = Map<String, dynamic>.from(value);
    row['id'] ??= encryptboxRows.length + 1;
    encryptboxRows.add(row);
    return row;
  }

  @override
  Future<Map<String, dynamic>> update({required String databaseTableName, required Map<String, dynamic> updatedValue}) async {
    final id = updatedValue['id'];
    final idx = encryptboxRows.indexWhere((r) => r['id'] == id);
    if (idx >= 0) encryptboxRows[idx] = Map<String, dynamic>.from(updatedValue);
    return Map<String, dynamic>.from(updatedValue);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePrefs implements Preferences {
  final Map<String, String> store = {};
  @override
  Future<bool> delete(String key) async { store.remove(key); return true; }
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<bool> send(String key, String value) async { store[key] = value; return true; }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVault implements NoteKeyVault {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeEncryptorService extends EncryptorService {
  FakeEncryptorService() : super();

  @override
  Cipher get algorithm => AesGcm.with128bits();

  @override
  Future<EncryptedNote> encrypt(String plainText, {required int userId}) async {
    return EncryptedNote(
      algorithm: algorithm.name,
      box: SecretBox(
        utf8.encode(plainText),
        nonce: List<int>.filled(12, 2),
        mac: Mac(List<int>.filled(16, 3)),
      ),
      wrappedKey: 'wrapped for $userId',
    );
  }

  @override
  Future<String> decrypt(EncryptBox encryptBox) async {
    return utf8.decode(encryptBox.cipherText);
  }
}

EncryptBox _box({required int id, required int userId, required String plainJson, DateTime? deletedAt}) {
  return EncryptBox(
    id: id,
    algorithm: 'AesGcm',
    userId: userId,
    codecrypt: 1,
    cipherText: utf8.encode(plainJson),
    nonce: const [1, 2, 3],
    mac: const [4, 5, 6],
    secretKey: const [7, 8, 9],
    deletedAt: deletedAt,
  );
}

void main() {
  group('CottonRepository', () {
    late FakeSqfliteService db;
    late FakeEncryptorService encryptor;

    setUp(() async {
      await locator.reset();
      db = FakeSqfliteService();
      locator.registerSingleton<SqfliteService>(db);
      locator.registerSingleton<Preferences>(_FakePrefs());
      locator.registerSingleton<NoteKeyVault>(_FakeVault());
      encryptor = FakeEncryptorService();
      locator.registerSingleton<EncryptorService>(encryptor);
    });

    tearDown(() async {
      await locator.reset();
    });

    test('getById decodes JSON payload and skips corrupt records', () async {
      final good = Cotton(
        id: UuidValue.fromString('00000000-0000-0000-0000-000000000001'),
        userId: 1,
        body: 'hello',
      );
      db.encryptboxRows.addAll([
        _box(id: 1, userId: 1, plainJson: jsonEncode(good.toJson())).toDbMap(),
        _box(id: 2, userId: 1, plainJson: '{not-json').toDbMap(),
      ]);

      final repo = CottonRepository();
      final result = await repo.getById(1);

      expect(result.length, 1);
      expect(result.first.body, 'hello');
    });

    test('getById supports legacy db-map payload shape', () async {
      final legacyMap = {
        'id': '00000000-0000-0000-0000-000000000002',
        'userId': 1,
        'body': 'legacy',
        'createdAt': null,
        'isCompleted': 0,
        'importanceLevel': 4,
      };
      db.encryptboxRows.add(_box(id: 3, userId: 1, plainJson: jsonEncode(legacyMap)).toDbMap());

      final repo = CottonRepository();
      final result = await repo.getById(1);

      expect(result.length, 1);
      expect(result.first.body, 'legacy');
      expect(result.first.isCompleted, isFalse);
    });

    test('an edit replaces an old readable key with a wrapped one', () async {
      final note = Cotton(
        id: UuidValue.fromString('00000000-0000-0000-0000-000000000003'),
        userId: 5,
        body: 'edited',
      );
      db.encryptboxRows.add(_box(id: 4, userId: 5, plainJson: '{}').toDbMap());

      await CottonRepository().updateById(4, note);

      expect(db.encryptboxRows.single['secretKey'], '[]');
      expect(db.encryptboxRows.single['wrappedKey'], 'wrapped for 5');
    });
  });
}
