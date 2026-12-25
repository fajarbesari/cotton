import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart' as sqflite_mobile;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart' show databaseFactoryFfiWeb;

class SqfliteService {
  static const int databaseVersion = 4;
  static const String databasecottonTableName = 'encryptbox';
  static const String databaseUserTableName = 'user';

  Database? _db;

  Future<Database> initialize() async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    DatabaseFactory dbFactory;
    String path;
    if (kIsWeb) {
      dbFactory = databaseFactoryFfiWeb;
      databaseFactory = dbFactory;
      path = join(await dbFactory.getDatabasesPath(), 'cotton.db');
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      // Use default sqflite factory on mobile.
      path = join(await sqflite_mobile.getDatabasesPath(), 'cotton.db');
      _db = await sqflite_mobile.openDatabase(
        path,
        version: databaseVersion,
        onConfigure: (db) async {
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
      );
      return _db!;
    } else {
      sqfliteFfiInit();
      dbFactory = databaseFactoryFfi;
      databaseFactory = dbFactory;
      path = join(await dbFactory.getDatabasesPath(), 'cotton.db');
    }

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

    // v2 -> v3: per-note reminder preference (F2 local notification).
    if (oldVersion < 3) {
      try {
        await db.execute(
          "ALTER TABLE $databasecottonTableName ADD COLUMN reminderEnabled INTEGER NOT NULL DEFAULT 1",
        );
      } catch (_) {
        // Column may already exist on partially-migrated/dev DBs.
      }
    }

    // v3 -> v4: sync metadata (ciphertext-only delta sync). Never stores secrets.
    if (oldVersion < 4) {
      try {
        await db.execute(
          "ALTER TABLE $databasecottonTableName ADD COLUMN updatedAt TEXT",
        );
      } catch (_) {
        // Column may already exist on partially-migrated/dev DBs.
      }
      try {
        await db.execute(
          "UPDATE $databasecottonTableName SET updatedAt = COALESCE(updatedAt, deletedAt, latestDecryptionAt, scheduleAt, datetime('now'))",
        );
      } catch (_) {}
    }
  }

  Future<void> _createSchema(Database db, {bool safe = false}) async {
    final prefix = safe ? 'CREATE TABLE IF NOT EXISTS' : 'CREATE TABLE';
    await db.execute(
      '$prefix $databaseUserTableName (id INTEGER PRIMARY KEY AUTOINCREMENT, login TEXT NOT NULL, firstname TEXT, lastname TEXT , pin TEXT)',
    );
    await db.execute(
      "$prefix $databasecottonTableName (id INTEGER PRIMARY KEY AUTOINCREMENT, algorithm TEXT NOT NULL, userId INTEGER NOT NULL, codecrypt INTEGER NOT NULL, cipherText TEXT NOT NULL, nonce TEXT NOT NULL, mac TEXT NOT NULL, secretKey TEXT NOT NULL, latestDecryptionAt TEXT, scheduleAt TEXT, deletedAt TEXT, reminderEnabled INTEGER NOT NULL DEFAULT 1, updatedAt TEXT, FOREIGN KEY(userId) REFERENCES user(id))",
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
