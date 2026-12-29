import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../http.dart';

/// What a user can keep in sync besides notes.
const _names = {'pin', 'name', 'avatar'};

/// The only accepted fields, so nothing readable can be stored by mistake.
const _fields = {'nonce', 'cipherText', 'mac', 'updatedAt'};

/// Profile settings, encrypted on the device with the account key (AMK). The
/// server never sees a PIN, a name or a picture.
void registerSettingsRoutes(Router router, AppDb db) {
  // GET /api/settings?after=<revision>: only what changed since then.
  router.get('/settings', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final after = int.tryParse(request.url.queryParameters['after'] ?? '0');
    if (after == null || after < 0) {
      return badRequest('after must be a revision number');
    }
    final items = db.listUserSettings(userId, after: after);
    return jsonResponse({
      'items': [for (final item in items) item.toJson()],
      'revision': items.lastOrNull?.revision ?? after,
    });
  });

  // PUT /api/settings/<name>: last write wins; 409 returns the newer one.
  router.put('/settings/<name>', (Request request, String name) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    if (!_names.contains(name)) {
      return jsonResponse({'error': 'Unknown setting'}, statusCode: 404);
    }
    final Map<String, dynamic> body;
    try {
      body = await readJsonBody(request) ?? <String, dynamic>{};
    } on FormatException {
      return badRequest('Request body must be a JSON object');
    }
    if (body.keys.any((key) => !_fields.contains(key))) {
      return badRequest('Only encrypted fields are accepted: '
          '${_fields.join(', ')}');
    }
    // The sizes AES-256-GCM uses.
    if (_byteLength(body['nonce']) != 12 || _byteLength(body['mac']) != 16) {
      return badRequest('nonce and mac must be base64 of 12 and 16 bytes');
    }
    if ((_byteLength(body['cipherText']) ?? 0) == 0) {
      return badRequest('cipherText must be base64');
    }
    final updatedAt = body['updatedAt'];
    final at = updatedAt is String ? DateTime.tryParse(updatedAt) : null;
    if (at == null) {
      return badRequest('updatedAt must be an ISO-8601 timestamp');
    }

    final result = db.upsertUserSettingLww(
      userId: userId,
      name: name,
      nonce: body['nonce'] as String,
      cipherText: body['cipherText'] as String,
      mac: body['mac'] as String,
      updatedAt: at,
    );
    return jsonResponse(
      result.record.toJson(),
      statusCode: result.accepted ? 200 : 409,
    );
  });
}

int? _byteLength(Object? value) {
  if (value is! String) return null;
  try {
    return base64Decode(value).length;
  } on FormatException {
    return null;
  }
}
