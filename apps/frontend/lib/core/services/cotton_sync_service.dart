import 'dart:async';
import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class CottonSyncResult {
  const CottonSyncResult({
    this.pulled = 0,
    this.pushed = 0,
    this.conflicts = 0,
    this.skipped = false,
    this.error,
  });

  final int pulled;
  final int pushed;
  final int conflicts;
  final bool skipped;
  final String? error;

  bool get ok => error == null;
}

/// Local-first ciphertext-only sync.
///
/// Invariants:
/// - Local SQLite is the source of truth for UI.
/// - NEVER syncs or logs raw `secretKey`, plaintext note, PIN, or password.
/// - Only ciphertext + metadata are sent/accepted.
/// - Remote IDs are deterministic UUIDv5 values derived from local int IDs.
class CottonSyncService {
  CottonSyncService(this._api, {SecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? locator<SecureStorage>();

  final CottonApiClient _api;
  final SecureStorage _secureStorage;

  static const _kAccessToken = 'cotton.backend.accessToken';
  static const _kRefreshToken = 'cotton.backend.refreshToken';
  static const _kSessionId = 'cotton.backend.sessionId';
  static const _kCursorSince = 'cotton.sync.cursorSince';
  static const _kLastPushAt = 'cotton.sync.lastPushAt';

  static const _uuid = Uuid();
  // Namespace.url.value from uuid package (URL namespace UUID).
  static final String _remoteIdNamespace = Namespace.url.value;
  static const _remoteIdPrefix = 'cotton.encryptbox.local.';

  Future<void>? _inFlight;
  Timer? _debounce;

  String remoteIdForLocalId(int localId) =>
      _uuid.v5(_remoteIdNamespace, '$_remoteIdPrefix$localId');

  int? localIdForRemoteId(String remoteId) {
    // Current deterministic UUIDv5 mapping.
    // We cannot reverse UUIDv5; try to match by scanning known local IDs via
    // caller. This helper only handles legacy local-<id> ids.
    if (remoteId.startsWith('local-')) {
      return int.tryParse(remoteId.substring('local-'.length));
    }
    return null;
  }

  Map<String, dynamic> _toCipherPayload(Map<String, dynamic> row) {
    final localId = row['id'];
    if (localId is! int) {
      throw StateError('Cannot sync encryptbox without local int id');
    }
    final updatedAt = _parseDate(row['updatedAt']) ?? DateTime.now().toUtc();
    return <String, dynamic>{
      'id': remoteIdForLocalId(localId),
      'algorithm': row['algorithm'],
      'codecrypt': row['codecrypt'],
      'cipherText': _decodeBytes(row['cipherText']),
      'nonce': _decodeBytes(row['nonce']),
      'mac': _decodeBytes(row['mac']),
      'latestDecryptionAt': row['latestDecryptionAt'],
      'scheduleAt': row['scheduleAt'],
      'deletedAt': row['deletedAt'],
      'reminderEnabled': (row['reminderEnabled'] as int?) != 0,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      // secretKey intentionally omitted.
    };
  }

  Future<void> persistSession() async {
    final access = _api.token;
    final refresh = _api.refreshToken;
    final sessionId = _api.sessionId;
    if (access != null && access.isNotEmpty) {
      await _secureStorage.save(_kAccessToken, access);
    }
    if (refresh != null && refresh.isNotEmpty) {
      await _secureStorage.save(_kRefreshToken, refresh);
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      await _secureStorage.save(_kSessionId, sessionId);
    }
  }

  Future<void> clearSession() async {
    await _secureStorage.delete(_kAccessToken);
    await _secureStorage.delete(_kRefreshToken);
    await _secureStorage.delete(_kSessionId);
  }

  Future<bool> restoreSession() async {
    final access = await _secureStorage.read(_kAccessToken);
    final refresh = await _secureStorage.read(_kRefreshToken);
    final sessionId = await _secureStorage.read(_kSessionId);
    _api.setToken((access != null && access.isNotEmpty) ? access : null);
    _api.setRefreshToken((refresh != null && refresh.isNotEmpty) ? refresh : null);
    _api.setSessionId((sessionId != null && sessionId.isNotEmpty) ? sessionId : null);
    return _api.hasSession;
  }

  /// Best-effort backend sign-in. Tries login then register.
  /// Never throws; local-first flow must continue even when backend is unavailable.
  Future<bool> signInOrRegisterBackend({
    required String username,
    required String password,
  }) async {
    try {
      await _api.login(username: username, password: password);
      await persistSession();
      return true;
    } catch (_) {
      // Try register then login path is handled by register returning tokens.
    }
    try {
      await _api.register(username: username, password: password);
      await persistSession();
      return true;
    } catch (_) {
      // If user exists but password differs / network down, ignore.
      try {
        await _api.login(username: username, password: password);
        await persistSession();
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  Future<void> signOutBackend() async {
    try {
      await _api.logout();
    } catch (_) {
      // Best-effort.
    } finally {
      await clearSession();
    }
  }

  /// Best-effort sync using the app's local SQLite DB.
  Future<CottonSyncResult> syncNowAuto() async {
    final db = await locator<SqfliteService>().initialize();
    return syncNow(db);
  }

  /// Debounced background sync after local mutations.
  void scheduleSync({Duration delay = const Duration(seconds: 2)}) {
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      unawaited(syncNowAuto());
    });
  }

  /// Restore backend session (if any) and sync. Safe to call on app/login restore.
  Future<CottonSyncResult> restoreAndSync() async {
    final restored = await restoreSession();
    if (!restored) return const CottonSyncResult(skipped: true);
    if (_api.token == null || _api.token!.isEmpty) {
      final bool refreshed;
      try {
        refreshed = await _api.refreshSession();
      } catch (_) {
        return const CottonSyncResult(skipped: true);
      }
      if (!refreshed) return const CottonSyncResult(skipped: true);
      await persistSession();
    }
    return syncNowAuto();
  }

  void dispose() {
    _debounce?.cancel();
  }

  /// Best-effort sync. Never throws to callers that want fire-and-forget.
  Future<CottonSyncResult> syncNow(Database db) async {
    if (_inFlight != null) {
      await _inFlight;
      return const CottonSyncResult(skipped: true);
    }
    final completer = Completer<void>();
    _inFlight = completer.future;
    try {
      final hasSession = await restoreSession();
      if (!hasSession) {
        return const CottonSyncResult(skipped: true);
      }
      // Ensure access token is fresh when only refresh token is present.
      if (_api.token == null || _api.token!.isEmpty) {
        final refreshed = await _api.refreshSession();
        if (!refreshed) {
          return const CottonSyncResult(skipped: true, error: 'No backend session');
        }
        await persistSession();
      }

      final pulled = await _pullAndApply(db);
      final pushed = await _pushChanged(db);
      await persistSession();
      return CottonSyncResult(pulled: pulled.pulled, pushed: pushed.pushed, conflicts: pushed.conflicts);
    } catch (e) {
      debugPrint('[CottonSync] sync failed: $e');
      return CottonSyncResult(error: e.toString());
    } finally {
      completer.complete();
      _inFlight = null;
    }
  }

  Future<_PullStats> _pullAndApply(Database db) async {
    var since = await _secureStorage.read(_kCursorSince);
    var pulled = 0;
    var guard = 0;
    while (true) {
      guard++;
      if (guard > 20) break; // safety cap
      final data = await _api.pullSync(since: since, limit: 100);
      final items = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      for (final item in items) {
        final applied = await _applyRemoteItem(db, item);
        if (applied) pulled++;
      }
      final nextSince = data['nextSince'];
      if (nextSince is String && nextSince.isNotEmpty) {
        since = nextSince;
        await _secureStorage.save(_kCursorSince, nextSince);
      }
      final hasMore = data['hasMore'] == true;
      if (!hasMore || items.isEmpty) break;
    }
    return _PullStats(pulled);
  }

  Future<_PushStats> _pushChanged(Database db) async {
    final rows = await db.query(SqfliteService.databasecottonTableName);
    if (rows.isEmpty) return const _PushStats(0, 0);

    final lastPushAt = _parseDate(await _secureStorage.read(_kLastPushAt));
    final pending = <Map<String, dynamic>>[];
    for (final row in rows) {
      final updatedAt = _parseDate(row['updatedAt']);
      final shouldPush = lastPushAt == null || updatedAt == null || updatedAt.toUtc().isAfter(lastPushAt.toUtc());
      if (!shouldPush) continue;
      pending.add(_toCipherPayload(row));
    }
    if (pending.isEmpty) return const _PushStats(0, 0);

    var pushed = 0;
    var conflicts = 0;
    // Batch in chunks of 100.
    for (var i = 0; i < pending.length; i += 100) {
      final chunk = pending.sublist(i, i + 100 > pending.length ? pending.length : i + 100);
      final res = await _api.pushSync(chunk);
      final accepted = ((res['accepted'] as List?) ?? const []).whereType<Map>().length;
      pushed += accepted;
      final conflictItems = ((res['conflicts'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      conflicts += conflictItems.length;
      for (final conflict in conflictItems) {
        final server = conflict['server'];
        if (server is Map) {
          await _applyRemoteItem(db, Map<String, dynamic>.from(server), serverAuthoritative: true);
        }
      }
    }

    await _secureStorage.save(_kLastPushAt, DateTime.now().toUtc().toIso8601String());
    return _PushStats(pushed, conflicts);
  }

  Future<bool> _applyRemoteItem(
    Database db,
    Map<String, dynamic> item, {
    bool serverAuthoritative = false,
  }) async {
    _assertCiphertextOnly(item);
    final remoteId = item['id'];
    if (remoteId is! String || remoteId.isEmpty) return false;

    final localId = await _resolveLocalId(db, remoteId);
    if (localId == null) {
      // No local secret key material available; cannot create decryptable row.
      return false;
    }

    final existingRows = await db.query(
      SqfliteService.databasecottonTableName,
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (existingRows.isEmpty) return false;
    final existing = existingRows.first;

    final remoteUpdatedAt = _parseDate(item['updatedAt']);
    final localUpdatedAt = _parseDate(existing['updatedAt']);
    if (!serverAuthoritative && remoteUpdatedAt != null && localUpdatedAt != null) {
      if (!remoteUpdatedAt.toUtc().isAfter(localUpdatedAt.toUtc())) {
        return false; // local is same/newer; keep local (LWW)
      }
    }

    // Update ciphertext/metadata only; preserve local secretKey.
    await db.update(
      SqfliteService.databasecottonTableName,
      {
        'algorithm': item['algorithm'] ?? existing['algorithm'],
        'codecrypt': item['codecrypt'] ?? existing['codecrypt'],
        'cipherText': jsonEncode(_asBytes(item['cipherText'], fallback: existing['cipherText'])),
        'nonce': jsonEncode(_asBytes(item['nonce'], fallback: existing['nonce'])),
        'mac': jsonEncode(_asBytes(item['mac'], fallback: existing['mac'])),
        'latestDecryptionAt': item['latestDecryptionAt'] ?? existing['latestDecryptionAt'],
        'scheduleAt': item.containsKey('scheduleAt') ? item['scheduleAt'] : existing['scheduleAt'],
        'deletedAt': item.containsKey('deletedAt') ? item['deletedAt'] : existing['deletedAt'],
        'reminderEnabled': item.containsKey('reminderEnabled')
            ? ((item['reminderEnabled'] == true) ? 1 : 0)
            : existing['reminderEnabled'],
        'updatedAt': (remoteUpdatedAt ?? DateTime.now().toUtc()).toUtc().toIso8601String(),
        // secretKey intentionally preserved.
      },
      where: 'id = ?',
      whereArgs: [localId],
    );
    return true;
  }

  Future<int?> _resolveLocalId(Database db, String remoteId) async {
    final legacy = localIdForRemoteId(remoteId);
    if (legacy != null) return legacy;

    // Deterministic mapping: find local row whose computed remoteId matches.
    // This avoids storing an extra mapping table while keeping IDs stable.
    final rows = await db.query(SqfliteService.databasecottonTableName, columns: ['id']);
    for (final row in rows) {
      final localId = row['id'];
      if (localId is! int) continue;
      if (remoteIdForLocalId(localId) == remoteId) return localId;
    }
    return null;
  }

  void _assertCiphertextOnly(Map<String, dynamic> payload) {
    const forbidden = {
      'plaintext',
      'plainText',
      'note',
      'message',
      'pin',
      'secretKey',
      'secret_key',
      'key',
    };
    final hit = payload.keys.where(forbidden.contains).toList();
    if (hit.isNotEmpty) {
      throw StateError('Refusing to apply forbidden sync fields: $hit');
    }
  }

  static List<int> _decodeBytes(dynamic value) {
    if (value is List) {
      return value.cast<num>().map((e) => e.toInt()).toList();
    }
    if (value is String) {
      final decoded = jsonDecode(value);
      if (decoded is List) {
        return decoded.cast<num>().map((e) => e.toInt()).toList();
      }
    }
    throw StateError('Invalid byte field in local encryptbox row');
  }

  static List<int> _asBytes(dynamic value, {required dynamic fallback}) {
    if (value is List) {
      return value.cast<num>().map((e) => e.toInt()).toList();
    }
    return _decodeBytes(fallback);
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }
}

class _PullStats {
  const _PullStats(this.pulled);
  final int pulled;
}

class _PushStats {
  const _PushStats(this.pushed, this.conflicts);
  final int pushed;
  final int conflicts;
}
