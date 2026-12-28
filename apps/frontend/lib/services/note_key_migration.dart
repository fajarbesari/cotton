import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'encryptor_service.dart';
import 'hive_box_service.dart';
import 'note_key_vault.dart';
import 'preferences.dart';

/// Moves this device from one readable key for all notes to wrapped keys.
///
/// Runs at every start and does nothing once finished. Never throws: when it
/// stops halfway, notes still open and the next start goes on.
Future<void> migrateNoteKeys({
  required Database db,
  required NoteKeyVault vault,
  required Preferences preferences,
  required HiveBoxService box,
}) async {
  try {
    final wrapped = await vault.prepare(db);

    // The old key doubles as the marker that the clean-up is not done yet.
    final oldKey = await preferences.get(EncryptorService.oldSecretKeyKey);
    if (!wrapped && oldKey == null) return;

    await _removeLeftovers(db);
    if (oldKey == null) return;

    // The old default; a deliberate choice of it cannot be told apart.
    final cipher = await preferences.get(EncryptorService.cipherKey);
    if (cipher == 'AesGcm') {
      await preferences.send(
        EncryptorService.cipherKey,
        EncryptorService.defaultAlgorithm.name,
      );
    }
    await preferences.delete(EncryptorService.oldSecretKeyKey);
    await box.compact();
  } catch (e) {
    // Not the message: a database error quotes the values, old keys included.
    debugPrint('[NoteKeys] migration stopped: ${e.runtimeType}');
  }
}

/// Rewrites the database file, so replaced keys do not stay in unused pages or
/// in the write-ahead log.
Future<void> _removeLeftovers(Database db) async {
  for (final statement in ['VACUUM', 'PRAGMA wal_checkpoint(TRUNCATE)']) {
    try {
      await db.rawQuery(statement);
    } catch (e) {
      debugPrint('[NoteKeys] ${e.runtimeType} during clean-up');
    }
  }
}
