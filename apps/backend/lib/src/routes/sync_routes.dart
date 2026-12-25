import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../http.dart';
import '../metrics.dart';
import '../models/encryptbox.dart';

bool _hasForbiddenKeys(Map<String, dynamic> body) {
  const forbidden = {
    'plaintext',
    'plainText',
    'note',
    'message',
    'pin',
    'password',
    'secretKey',
    'secret_key',
    'key',
    'amk',
    'amk_raw',
    'masterKey',
    'master_key',
    'dek',
    'dek_raw',
    'privateKey',
    'private_key',
  };
  return body.keys.any(forbidden.contains);
}

String? _validateId(String? id) {
  if (id == null || id.trim().isEmpty) return 'id is required';
  if (id.length > 128) return 'id is too long';
  final ok = RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(id);
  if (!ok) return 'id contains invalid characters';
  return null;
}

/// Delta sync endpoints (ciphertext-only).
///
/// Conflict rule: last-write-wins (LWW) by `updatedAt`.
/// - Server accepts an incoming record only when incoming.updatedAt is strictly
///   after the stored updatedAt.
/// - Tie/older incoming record => conflict; server record is returned.
/// - An id owned by another user => conflict without the stored record.
/// - Server is authoritative on ownership and final stored timestamps.
/// - Tombstones (`deletedAt` set) are synced like normal records.
void registerSyncRoutes(Router router, AppDb db) {
  // GET /api/sync/pull?since=<iso8601>&sinceId=<id>&limit=<n>&cursor=<opaque>
  // Also mounted under /v1/ => /v1/sync/pull.
  //
  // `since` is the server arrival time from the previous `nextSince`; clients
  // must treat it as opaque and not derive it from `updatedAt`.
  // `cursor` is base64url(JSON({"since":...,"id":...})) as an alternative.
  // `sinceId`/`nextId` are kept for existing clients; `since` is already exact.
  router.get('/sync/pull', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }

    final qp = request.url.queryParameters;
    final sinceParam = qp['since'];
    final sinceIdParam = qp['sinceId'];
    final cursorParam = qp['cursor'];

    DateTime? since;
    String? sinceId;

    // Opaque cursor (optional convenience). Explicit since/sinceId take precedence.
    if ((sinceParam == null || sinceParam.trim().isEmpty) &&
        (sinceIdParam == null || sinceIdParam.trim().isEmpty) &&
        cursorParam != null &&
        cursorParam.trim().isNotEmpty) {
      try {
        final normalized = base64Url.normalize(cursorParam.trim());
        final decoded = jsonDecode(utf8.decode(base64Url.decode(normalized)));
        if (decoded is! Map) {
          return badRequest('cursor must be a base64url JSON object');
        }
        final cursorSince = decoded['since'];
        final cursorId = decoded['id'];
        if (cursorSince is String && cursorSince.trim().isNotEmpty) {
          since = DateTime.tryParse(cursorSince);
          if (since == null) {
            return badRequest('cursor.since must be an ISO-8601 timestamp');
          }
          since = since.toUtc();
        }
        if (cursorId is String && cursorId.trim().isNotEmpty) {
          sinceId = cursorId;
        }
      } catch (_) {
        return badRequest('cursor must be valid base64url JSON');
      }
    }

    if (sinceParam != null && sinceParam.trim().isNotEmpty) {
      since = DateTime.tryParse(sinceParam);
      if (since == null) {
        return badRequest('since must be an ISO-8601 timestamp');
      }
      since = since.toUtc();
    }
    if (sinceIdParam != null && sinceIdParam.trim().isNotEmpty) {
      sinceId = sinceIdParam.trim();
    }

    // Guard: sinceId without since is ambiguous.
    if (since == null && sinceId != null) {
      return badRequest('sinceId requires since');
    }
    if (sinceId != null) {
      if (sinceId.length > 128 ||
          !RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(sinceId)) {
        return badRequest('sinceId is invalid');
      }
    }

    final limitParam = qp['limit'];
    final limit = limitParam == null ? 100 : int.tryParse(limitParam);
    if (limit == null || limit <= 0 || limit > 500) {
      return badRequest('limit must be 1..500');
    }

    final items = db.listChangedSince(
      userId: userId,
      since: since,
      limit: limit,
    );
    final last = items.isNotEmpty ? items.last : null;
    final nextSinceDt = last?.receivedAt ?? since;
    final nextId = last?.box.id ?? (since != null ? sinceId : null);
    String? nextCursor;
    if (nextSinceDt != null && nextId != null && nextId.isNotEmpty) {
      nextCursor = base64Url
          .encode(utf8.encode(jsonEncode({
            'since': nextSinceDt.toIso8601String(),
            'id': nextId,
          })))
          .replaceAll('=', '');
    }

    return jsonResponse({
      'items': items.map((e) => e.box.toJson()).toList(),
      // Legacy fields preserved.
      'nextSince': nextSinceDt?.toIso8601String(),
      // New composite cursor fields (additive).
      'nextId': nextId,
      'nextCursor': nextCursor,
      'hasMore': items.length == limit,
      'limit': limit,
    });
  });

  // POST /api/sync/push
  // Body: { "items": [ EncryptBoxDto, ... ] }
  router.post('/sync/push', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }

    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    final rawItems = body['items'];
    if (rawItems is! List) {
      return badRequest('items is required and must be an array');
    }
    if (rawItems.length > 500) {
      return badRequest('items batch too large (max 500)');
    }

    final accepted = <Map<String, dynamic>>[];
    final conflicts = <Map<String, dynamic>>[];
    final errors = <Map<String, dynamic>>[];

    for (var i = 0; i < rawItems.length; i++) {
      final raw = rawItems[i];
      if (raw is! Map) {
        errors.add({'index': i, 'error': 'item must be an object'});
        continue;
      }
      final item = Map<String, dynamic>.from(raw);
      if (_hasForbiddenKeys(item)) {
        errors.add({
          'index': i,
          'id': item['id'],
          'error':
              'Forbidden fields present. Backend accepts ciphertext-only payloads (no plaintext/PIN/secret key).'
        });
        continue;
      }

      final EncryptBoxDto dto;
      try {
        dto = EncryptBoxDto.fromJson({...item, 'userId': userId});
      } catch (e) {
        errors.add(
            {'index': i, 'id': item['id'], 'error': 'Invalid payload: $e'});
        continue;
      }

      final idErr = _validateId(dto.id);
      if (idErr != null) {
        errors.add({'index': i, 'id': dto.id, 'error': idErr});
        continue;
      }

      // Ensure updatedAt exists for LWW; client should provide it. If missing,
      // server assigns now (safe default).
      final candidate = dto.copyWith(
        userId: userId,
        updatedAt: (dto.updatedAt ?? DateTime.now()).toUtc(),
      );
      final result = db.upsertLww(candidate);
      if (result.accepted) {
        accepted.add(result.record.toJson());
      } else if (result.record.userId != userId) {
        // Never return another user's record.
        conflicts.add({'id': candidate.id, 'reason': 'ownership_conflict'});
      } else {
        conflicts.add({
          'id': candidate.id,
          'reason': 'conflict_lww_or_ownership',
          'server': result.record.toJson(),
        });
      }
    }

    final metrics = request.context[metricsContextKey];
    if (metrics is AppMetrics) {
      if (conflicts.isNotEmpty) {
        metrics.incNamed('sync_push_conflicts', conflicts.length);
      }
      if (accepted.isNotEmpty) {
        metrics.incNamed('sync_push_accepted', accepted.length);
      }
    }

    return jsonResponse({
      'ok': errors.isEmpty,
      'accepted': accepted,
      'conflicts': conflicts,
      'errors': errors,
      'counts': {
        'received': rawItems.length,
        'accepted': accepted.length,
        'conflicts': conflicts.length,
        'errors': errors.length,
      },
    });
  });
}
