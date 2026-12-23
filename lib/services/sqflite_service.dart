import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart' show databaseFactoryFfiWeb;

class SqfliteService {
  static const int databaseVersion = 2;
  static const String databaseCrypnoteTableName = 'encryptbox';
  static const String databaseUserTableName = 'user';

  Database? _db;

  Future<Database> initialize() async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    DatabaseFactory dbFactory;
    if (kIsWeb) {
      dbFactory = databaseFactoryFfiWeb;
    } else {
      sqfliteFfiInit();
      dbFactory = databaseFactoryFfi;
    }

    databaseFactory = dbFactory;
    final path = join(await dbFactory.getDatabasesPath(), 'crypnote.db');

    _db = await dbFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (db) async {
          // Best-effort; some platforms/backends may not support it.
          try {
            await db.execute('PRAGMA foreign_keys = ON');
          } catch (_) {}
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _migrate(db, oldVersion, newVersion);
        },
      ),
    );

    return _db!;
  }

  Future<void> _migrate(Database db, int oldVersion, int newVersion) async {
    // v1 -> v2: baseline schema (no column-level changes required).
    if (oldVersion < 2) {
      await _createSchema(db, safe: true);
    }

    // Future migrations:
    // if (oldVersion < 3) { ... }
  }

  Future<void> _createSchema(Database db, {bool safe = false}) async {
    final prefix = safe ? 'CREATE TABLE IF NOT EXISTS' : 'CREATE TABLE';
    await db.execute(
      '$prefix $databaseUserTableName (id INTEGER PRIMARY KEY AUTOINCREMENT, login TEXT NOT NULL, firstname TEXT, lastname TEXT , pin TEXT)',
    );
    await db.execute(
      '$prefix $databaseCrypnoteTableName (id INTEGER PRIMARY KEY AUTOINCREMENT, algorithm TEXT NOT NULL, userId INTEGER NOT NULL, codecrypt INTEGER NOT NULL, cipherText TEXT NOT NULL, nonce TEXT NOT NULL, mac TEXT NOT NULL, secretKey TEXT NOT NULL, latestDecryptionAt TEXT, scheduleAt TEXT , deletedAt TEXT, FOREIGN KEY(userId) REFERENCES user(id))',
    );
  }

  Future<Map<String, dynamic>> insert(String databaseTableName, Map<String, dynamic> value) async {
    final db = await initialize();
    final id = await db.insert(databaseTableName, value, conflictAlgorithm: ConflictAlgorithm.replace);
    final record = Map<String, dynamic>.from(value);
    record['id'] = id;
    return record;
  }

  Future<List<Map<String, dynamic>>> take(
    String databaseTableName, {
    String? where,
    List<Object?>? whereArgs,
    int? limit,
  }) async {
    final db = await initialize();
    return db.query(
      databaseTableName,
      where: where,
      whereArgs: whereArgs,
      limit: limit,
    );
  }

  Future<int> delete(String databaseTableName, int id) async {
    final db = await initialize();
    return db.delete(
      databaseTableName,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Map<String, dynamic>> update({
    required String databaseTableName,
    required Map<String, dynamic> updatedValue,
  }) async {
    final db = await initialize();
    final id = updatedValue['id'];
    if (id == null) {
      return insert(databaseTableName, updatedValue);
    }

    await db.update(
      databaseTableName,
      updatedValue,
      where: 'id = ?',
      whereArgs: [id],
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    return Map<String, dynamic>.from(updatedValue);
  }
}
