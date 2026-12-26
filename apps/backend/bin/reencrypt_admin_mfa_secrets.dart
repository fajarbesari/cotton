import 'dart:io';

import 'package:cotton_backend/src/admin/secret_cipher.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';

Future<void> main(List<String> args) async {
  final dryRun = args.contains('--dry-run');
  final dotEnv = loadDotEnv();
  final config = AppConfig.fromEnv(dotEnv);

  if (config.adminMfaEncryptionKey == null) {
    stderr.writeln(
      'ADMIN_MFA_ENCRYPTION_KEY is not set. Nothing to re-encrypt.',
    );
    exitCode = 2;
    return;
  }

  final cipher = MaybeAdminSecretCipher(
    AdminSecretCipher(
      config.adminMfaEncryptionKey!,
      fallbackKeys: config.adminMfaEncryptionPreviousKeys,
    ),
  );
  final db = AppDb.open(config.dbPath, cipher);

  var scanned = 0;
  var migrated = 0;
  var skipped = 0;
  var failed = 0;

  try {
    final rows = db.db.select(
      '''SELECT id, username, mfa_secret, mfa_pending_secret
         FROM admin_users
         WHERE mfa_secret IS NOT NULL OR mfa_pending_secret IS NOT NULL
         ORDER BY id''',
    );

    for (final row in rows) {
      scanned++;
      final id = row['id'] as String;
      final updates = <String, String>{};

      for (final field in const ['mfa_secret', 'mfa_pending_secret']) {
        final stored = row[field];
        if (stored is! String || stored.isEmpty) continue;

        final result = await cipher.decryptFromStoreDetailed(stored);
        final value = result?.value;
        if (result == null || value == null) {
          continue;
        }
        if (value.isEmpty && AdminSecretCipher.isEncryptedValue(stored)) {
          // Encrypted but undecryptable with current+previous keys. Do not overwrite.
          stderr.writeln(
            'WARN: could not decrypt $field for admin user id=$id; leaving unchanged',
          );
          failed++;
          continue;
        }

        final needsMigration = result.usedFallbackKey ||
            (!AdminSecretCipher.isEncryptedValue(stored) && value.isNotEmpty);
        if (!needsMigration) {
          continue;
        }

        final rewrapped = await cipher.encryptForStore(value);
        if (rewrapped == null || rewrapped == stored) {
          continue;
        }
        updates[field] = rewrapped;
      }

      if (updates.isEmpty) {
        skipped++;
        continue;
      }

      if (dryRun) {
        stdout.writeln(
          'DRY RUN: would re-encrypt ${updates.keys.join(', ')} for admin user id=$id',
        );
        migrated++;
        continue;
      }

      db.db.execute('BEGIN');
      try {
        // Re-read to avoid clobbering concurrent changes.
        final fresh = db.db.select(
          'SELECT mfa_secret, mfa_pending_secret FROM admin_users WHERE id = ? LIMIT 1',
          [id],
        );
        if (fresh.isEmpty) {
          db.db.execute('ROLLBACK');
          skipped++;
          continue;
        }
        final freshRow = fresh.first;
        var changed = false;
        for (final entry in updates.entries) {
          final currentStored = freshRow[entry.key];
          if (currentStored != row[entry.key]) {
            // Concurrently changed; skip this field safely.
            continue;
          }
          db.db.execute(
            'UPDATE admin_users SET ${entry.key} = ? WHERE id = ?',
            [entry.value, id],
          );
          changed = true;
        }
        db.db.execute('COMMIT');
        if (changed) {
          migrated++;
          stdout.writeln(
            'Re-encrypted ${updates.keys.join(', ')} for admin user id=$id',
          );
        } else {
          skipped++;
        }
      } catch (e) {
        db.db.execute('ROLLBACK');
        stderr.writeln('ERROR: failed to update admin user id=$id: ${e.runtimeType}');
        failed++;
      }
    }

    stdout.writeln(
      'Admin MFA secret re-encryption complete. scanned=$scanned migrated=$migrated skipped=$skipped failed=$failed dryRun=$dryRun',
    );
    if (failed > 0) {
      exitCode = 1;
    }
  } finally {
    db.close();
  }
}
