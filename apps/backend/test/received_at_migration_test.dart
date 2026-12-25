import 'dart:io';

import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/models/encryptbox.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  test('rows from before received_at are pulled again by every old cursor', () {
    final dir = Directory.systemTemp.createTempSync('cotton_db_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/old.db';

    // The newest edit time is ahead of the server clock (allowed skew).
    final ahead = DateTime.now().toUtc().add(const Duration(minutes: 4));
    final old = sqlite3.open(path);
    old.execute('''
      CREATE TABLE encryptboxes (
        id TEXT PRIMARY KEY, user_id TEXT, algorithm TEXT NOT NULL,
        codecrypt INTEGER, cipher_text TEXT NOT NULL, nonce TEXT NOT NULL,
        mac TEXT NOT NULL, latest_decryption_at TEXT, schedule_at TEXT,
        deleted_at TEXT, reminder_enabled INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT
      )''');
    for (final (id, at) in [
      ('ahead', ahead.toIso8601String()),
      ('missed', '2026-01-01T00:00:00.000Z'),
    ]) {
      old.execute(
          "INSERT INTO encryptboxes (id, user_id, algorithm, cipher_text, nonce, mac, updated_at) VALUES (?, 'u', 'AesGcm', '[1]', '[2]', '[3]', ?)",
          [id, at]);
    }
    old.dispose();

    var db = AppDb.open(path);
    final pulled = db.listChangedSince(userId: 'u', since: ahead, limit: 10);
    expect(pulled.map((e) => e.box.id), ['missed', 'ahead']);

    // Later writes still sort after the migrated rows, also after a restart,
    // and reopening does not stamp anything twice.
    db.close();
    db = AppDb.open(path);
    addTearDown(db.close);
    db.upsertLww(EncryptBoxDto.fromJson({
      'id': 'later',
      'userId': 'u',
      'algorithm': 'AesGcm',
      'cipherText': [1],
      'nonce': [2],
      'mac': [3],
      'updatedAt': '2026-01-01T00:00:00.000Z',
    }));
    final next = db.listChangedSince(
        userId: 'u', since: pulled.last.receivedAt, limit: 10);
    expect(next.map((e) => e.box.id), ['later']);
  });
}
