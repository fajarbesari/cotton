import 'package:drift/drift.dart';

// NOTE: Drift schema is scaffolded but not wired into the app runtime yet.
// The active runtime database is SqfliteService.

class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get login => text()();
  TextColumn get firstname => text().nullable()();
  TextColumn get lastname => text().nullable()();
  TextColumn get pin => text().nullable()();
}

class EncryptBoxes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId => integer()();
  TextColumn get cipherText => text().nullable()();
  TextColumn get mac => text().nullable()();
  TextColumn get nonce => text().nullable()();
  TextColumn get secretKey => text().nullable()();
}
