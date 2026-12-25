import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:sqflite/sqflite.dart';

/// Local-first ciphertext-only sync.
///
/// Production decisions (coded):
/// - Secret keys NEVER leave device (no secretKey in payloads).
/// - Remote ID strategy: `local-<localIntId>` (stable per local row).
/// - Pull applies metadata/ciphertext only to existing local rows; it does NOT
///   create decryptable cross-device rows because secret keys are local-only.
/// - Conflict rule: last-write-wins by updatedAt/remote presence (scaffold).
class CottonSyncService {
  CottonSyncService(this._api);
  final CottonApiClient _api;

  Map<String, dynamic> _toCipherPayload(EncryptBox box) {
    final localId = box.id;
    if (localId == null) {
      throw StateError('Cannot sync encryptbox without local id');
    }
    return {
      'id': 'local-$localId',
      'algorithm': box.algorithm,
      'codecrypt': box.codecrypt,
      'cipherText': box.cipherText,
      'nonce': box.nonce,
      'mac': box.mac,
      'latestDecryptionAt': box.latestDecryptionAt?.toIso8601String(),
      'scheduleAt': box.scheduleAt?.toIso8601String(),
      'deletedAt': box.deletedAt?.toIso8601String(),
      'reminderEnabled': box.reminderEnabled,
      // secretKey intentionally omitted
    };
  }

  Future<int> pushAllLocal(Database db) async {
    final rows = await db.query('encryptbox');
    var pushed = 0;
    for (final row in rows) {
      final box = EncryptBoxDbX.fromDbMap(row);
      await _api.upsertEncryptBox(_toCipherPayload(box));
      pushed++;
    }
    return pushed;
  }

  /// Pulls remote ciphertext boxes and applies safe updates to local rows.
  /// Returns number of local rows updated.
  Future<int> pullAndApply(Database db) async {
    final remote = await _api.listEncryptBoxes();
    var updated = 0;
    for (final item in remote) {
      final id = item['id'];
      if (id is! String || !id.startsWith('local-')) continue;
      final localId = int.tryParse(id.substring('local-'.length));
      if (localId == null) continue;
      final existing = await db.query('encryptbox', where: 'id = ?', whereArgs: [localId], limit: 1);
      if (existing.isEmpty) {
        // No local key material available; skip creating undecryptable row.
        continue;
      }
      // Update ciphertext/metadata only; preserve local secretKey.
      await db.update(
        'encryptbox',
        {
          'algorithm': item['algorithm'],
          'codecrypt': item['codecrypt'],
          'cipherText': jsonEncode((item['cipherText'] as List).cast<int>()),
          'nonce': jsonEncode((item['nonce'] as List).cast<int>()),
          'mac': jsonEncode((item['mac'] as List).cast<int>()),
          'latestDecryptionAt': item['latestDecryptionAt'],
          'scheduleAt': item['scheduleAt'],
          'deletedAt': item['deletedAt'],
          'reminderEnabled': (item['reminderEnabled'] == true) ? 1 : 0,
        },
        where: 'id = ?',
        whereArgs: [localId],
      );
      updated++;
    }
    return updated;
  }
}
