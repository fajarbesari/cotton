import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth.dart';
import '../db.dart';
import '../http.dart';

bool _hasForbiddenKeys(Map<String, dynamic> body) {
  // Ciphertext-only: never accept raw key material or secrets.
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

String? _asNonEmptyString(Map<String, dynamic> body, String name,
    {int maxLen = 4096}) {
  final v = body[name];
  if (v is! String || v.trim().isEmpty) return null;
  final t = v.trim();
  if (t.length > maxLen) return null;
  return t;
}

/// Key bundle endpoints (ciphertext-only metadata).
///
/// Stores the user's encrypted AMK bundle. The server never sees the raw AMK,
/// password-derived KEK, or any plaintext.
void registerKeyRoutes(Router router, AppDb db) {
  // GET /api/keys/bundle
  router.get('/keys/bundle', (Request request) async {
    final userId = currentUserId(request);
    if (userId == null) {
      return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
    }
    final bundle = db.getKeyBundle(userId);
    if (bundle == null) {
      return jsonResponse({'error': 'Not found'}, statusCode: 404);
    }
    return jsonResponse(bundle.toJson());
  });

  // PUT /api/keys/bundle (upsert)
  router.put('/keys/bundle', (Request request) async {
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
        'Forbidden fields present. Key bundle accepts encrypted metadata only (no raw keys/password/plaintext).',
      );
    }

    final kdfName = _asNonEmptyString(body, 'kdf_name', maxLen: 64);
    final kdfSalt = _asNonEmptyString(body, 'kdf_salt', maxLen: 256);
    final wrapAlg = _asNonEmptyString(body, 'wrap_alg', maxLen: 64);
    final amkNonce = _asNonEmptyString(body, 'amk_nonce', maxLen: 256);
    final amkCipherText = _asNonEmptyString(body, 'amk_cipher_text', maxLen: 8192);
    final amkMac = _asNonEmptyString(body, 'amk_mac', maxLen: 256);

    final versionRaw = body['version'];
    final version = versionRaw is int ? versionRaw : 1;
    if (version < 1 || version > 100) {
      return badRequest('version must be 1..100');
    }

    final paramsRaw = body['kdf_params'];
    if (paramsRaw == null || paramsRaw is! Map) {
      return badRequest('kdf_params is required and must be an object');
    }
    final kdfParams = Map<String, dynamic>.from(paramsRaw);

    // Basic sanity: kdf params must be JSON-safe primitives only and bounded.
    if (kdfParams.isEmpty || kdfParams.length > 32) {
      return badRequest('kdf_params must contain 1..32 entries');
    }
    for (final entry in kdfParams.entries) {
      final k = entry.key;
      final v = entry.value;
      if (k.isEmpty || k.length > 64) {
        return badRequest('kdf_params keys must be non-empty and short');
      }
      final ok = v is num || v is String || v is bool;
      if (!ok) {
        return badRequest('kdf_params values must be scalar (num/string/bool)');
      }
      if (v is String && v.length > 256) {
        return badRequest('kdf_params string values are too long');
      }
    }

    final missing = <String>[];
    if (kdfName == null) missing.add('kdf_name');
    if (kdfSalt == null) missing.add('kdf_salt');
    if (wrapAlg == null) missing.add('wrap_alg');
    if (amkNonce == null) missing.add('amk_nonce');
    if (amkCipherText == null) missing.add('amk_cipher_text');
    if (amkMac == null) missing.add('amk_mac');
    if (missing.isNotEmpty) {
      return badRequest('Missing/invalid fields: ${missing.join(', ')}');
    }

    // Allow only known algorithms for v1 (defense in depth; client enforces too).
    const allowedKdf = {'argon2id', 'pbkdf2-hmac-sha256'};
    const allowedWrap = {'aes-256-gcm'};
    if (!allowedKdf.contains(kdfName)) {
      return badRequest('Unsupported kdf_name');
    }
    if (!allowedWrap.contains(wrapAlg)) {
      return badRequest('Unsupported wrap_alg');
    }

    final stored = db.upsertKeyBundle(
      userId: userId,
      version: version,
      kdfName: kdfName!,
      kdfSalt: kdfSalt!,
      kdfParams: kdfParams,
      wrapAlg: wrapAlg!,
      amkNonce: amkNonce!,
      amkCipherText: amkCipherText!,
      amkMac: amkMac!,
    );
    return jsonResponse(stored.toJson());
  });
}
