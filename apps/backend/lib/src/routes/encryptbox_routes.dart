import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../http.dart';
import '../models/encryptbox.dart';

// Ciphertext-only API. Never accept plaintext note fields, PINs, or raw
// decryption secret keys. Ownership is enforced via authenticated user context.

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
  // Allow UUIDs and legacy int-as-string ids; disallow path-breaking chars.
  final ok = RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(id);
  if (!ok) return 'id contains invalid characters';
  return null;
}

EncryptBoxDto _withServerTimestamps(EncryptBoxDto dto, {DateTime? updatedAt}) {
  return dto.copyWith(updatedAt: (updatedAt ?? DateTime.now()).toUtc());
}

void registerEncryptBoxRoutes(Router router, AppDb db) {
  // GET /api/encryptboxes?limit=&offset=
  router.get('/encryptboxes', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final limitParam = request.url.queryParameters['limit'];
    final offsetParam = request.url.queryParameters['offset'];
    final limit = limitParam == null ? 200 : int.tryParse(limitParam);
    final offset = offsetParam == null ? 0 : int.tryParse(offsetParam);
    if (limit == null || limit <= 0 || limit > 500) {
      return badRequest('limit must be 1..500');
    }
    if (offset == null || offset < 0) {
      return badRequest('offset must be >= 0');
    }
    final items = db.listActive(userId: userId);
    final page = items.skip(offset).take(limit).toList();
    return jsonResponse({
      'items': page.map((e) => e.toJson()).toList(),
      'pagination': {
        'limit': limit,
        'offset': offset,
        'returned': page.length,
        'hasMore': offset + page.length < items.length,
        'totalActive': items.length,
      }
    });
  });

  // POST /api/encryptboxes
  router.post('/encryptboxes', (Request request) async {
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

    if (_hasForbiddenKeys(body)) {
      return badRequest(
        'Forbidden fields present. Backend accepts ciphertext-only payloads (no plaintext/PIN/secret key).',
      );
    }

    final EncryptBoxDto dto;
    try {
      dto = EncryptBoxDto.fromJson({...body, 'userId': userId});
    } catch (e) {
      return badRequest('Invalid encryptbox payload: $e');
    }

    final idErr = _validateId(dto.id);
    if (idErr != null) return badRequest(idErr);

    // Ownership guard: prevent cross-user overwrite/takeover by ID.
    final existingOwner = db.ownerUserIdForEncryptBox(dto.id!);
    if (existingOwner != null && existingOwner != userId) {
      return jsonResponse({
        'error': 'Conflict',
        'code': 'ownership_conflict',
      }, statusCode: 409);
    }

    final stored = _withServerTimestamps(dto);
    db.upsert(stored);
    return jsonResponse(stored.toJson(), statusCode: 201);
  });

  // GET /api/encryptboxes/<id>
  router.get('/encryptboxes/<id>', (Request request, String id) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final idErr = _validateId(id);
    if (idErr != null) return badRequest(idErr);
    final item = db.getById(id, userId: userId);
    if (item == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    return jsonResponse(item.toJson());
  });

  // PUT /api/encryptboxes/<id>
  router.put('/encryptboxes/<id>', (Request request, String id) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final idErr = _validateId(id);
    if (idErr != null) return badRequest(idErr);
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }

    if (_hasForbiddenKeys(body)) {
      return badRequest(
        'Forbidden fields present. Backend accepts ciphertext-only payloads (no plaintext/PIN/secret key).',
      );
    }

    final existing = db.getById(id, userId: userId);
    if (existing == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }

    try {
      final merged = <String, dynamic>{
        ...existing.toJson(),
        ...body,
        'id': id,
        'userId': userId,
      };
      final updated = _withServerTimestamps(EncryptBoxDto.fromJson(merged));
      db.upsert(updated);
      return jsonResponse(updated.toJson());
    } catch (e) {
      return badRequest('Invalid encryptbox payload: $e');
    }
  });

  // DELETE /api/encryptboxes/<id> (soft delete)
  router.delete('/encryptboxes/<id>', (Request request, String id) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final idErr = _validateId(id);
    if (idErr != null) return badRequest(idErr);
    final existing = db.getById(id, userId: userId);
    if (existing == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    final now = DateTime.now().toUtc();
    // Preserve all ciphertext/envelope fields; only mark tombstone + bump updatedAt.
    final deleted = existing.copyWith(
      userId: userId,
      deletedAt: now,
      updatedAt: now,
    );
    db.upsert(deleted);
    return jsonResponse(
        {'ok': true, 'id': id, 'deletedAt': now.toIso8601String()});
  });
}
