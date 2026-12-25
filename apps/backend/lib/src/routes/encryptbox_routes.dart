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
    'secretKey',
    'secret_key',
    'key',
  };
  return body.keys.any(forbidden.contains);
}

void registerEncryptBoxRoutes(Router router, AppDb db) {
  // GET /api/encryptboxes
  router.get('/encryptboxes', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final items = db.listActive(userId: userId);
    return jsonResponse({'items': items.map((e) => e.toJson()).toList()});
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

    if (dto.id == null || dto.id!.isEmpty) return badRequest('id is required');
    if (dto.algorithm.isEmpty) return badRequest('algorithm is required');

    db.upsert(dto);
    return jsonResponse(dto.toJson(), statusCode: 201);
  });

  // GET /api/encryptboxes/<id>
  router.get('/encryptboxes/<id>', (Request request, String id) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final item = db.getById(id, userId: userId);
    if (item == null) return jsonResponse({'error': 'Not found'}, statusCode: 404);
    return jsonResponse(item.toJson());
  });

  // PUT /api/encryptboxes/<id>
  router.put('/encryptboxes/<id>', (Request request, String id) async {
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

    final existing = db.getById(id, userId: userId);
    if (existing == null) return jsonResponse({'error': 'Not found'}, statusCode: 404);

    try {
      final merged = <String, dynamic>{...existing.toJson(), ...body, 'id': id, 'userId': userId};
      final updated = EncryptBoxDto.fromJson(merged);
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
    final existing = db.getById(id, userId: userId);
    if (existing == null) return jsonResponse({'error': 'Not found'}, statusCode: 404);
    final deleted = EncryptBoxDto(
      id: existing.id,
      userId: existing.userId,
      algorithm: existing.algorithm,
      codecrypt: existing.codecrypt,
      cipherText: existing.cipherText,
      nonce: existing.nonce,
      mac: existing.mac,
      latestDecryptionAt: existing.latestDecryptionAt,
      scheduleAt: existing.scheduleAt,
      deletedAt: DateTime.now().toUtc(),
      reminderEnabled: existing.reminderEnabled,
    );
    db.upsert(deleted);
    return jsonResponse({'ok': true});
  });
}
