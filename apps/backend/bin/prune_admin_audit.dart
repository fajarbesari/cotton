import 'dart:io';

import 'package:cotton_backend/src/admin/secret_cipher.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';

/// Controlled admin-audit prune (metadata-only).
///
/// Deletes admin_audit_log rows older than ADMIN_AUDIT_RETENTION_DAYS.
/// No-op when retention is disabled (0). Prints counts only (no secrets).
///
/// Usage:
///   dart run bin/prune_admin_audit.dart
Future<void> main(List<String> args) async {
  final dotEnv = loadDotEnv();
  final config = AppConfig.fromEnv(dotEnv);
  final adminSecretCipher = MaybeAdminSecretCipher(
    config.adminMfaEncryptionKey == null
        ? null
        : AdminSecretCipher(
            config.adminMfaEncryptionKey!,
            fallbackKeys: config.adminMfaEncryptionPreviousKeys,
          ),
  );
  final db = AppDb.open(config.dbPath, adminSecretCipher);
  try {
    final retentionDays = config.adminAuditRetentionDays;
    if (retentionDays <= 0) {
      stdout.writeln('admin_audit_prune: skipped (ADMIN_AUDIT_RETENTION_DAYS=0)');
      return;
    }
    final deleted = db.pruneAdminAuditLogs(retentionDays: retentionDays);
    stdout.writeln(
        'admin_audit_prune: deleted=$deleted retentionDays=$retentionDays');
  } finally {
    db.close();
  }
}
