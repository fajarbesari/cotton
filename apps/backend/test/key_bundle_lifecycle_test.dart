import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Key bundle lifecycle (rotation/rewrap)', () {
    late TestApp app;
    late String tokenA;

    setUp(() async {
      app = TestApp.create();
      final a = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'user_a@example.com',
        'password': 'password123',
      });
      tokenA = (a['body'] as Map<String, dynamic>)['accessToken'] as String;
    });

    tearDown(() => app.close());

    Map<String, Object?> bundle({
      int version = 1,
      String salt = 'c2FsdC1iYXNlNjQ=',
      String cipher = 'Y2lwaGVyLWJhc2U2NA==',
      int? previousVersion,
      String? rotatedAt,
      String kdfName = 'argon2id',
    }) =>
        {
          'version': version,
          'kdf_name': kdfName,
          'kdf_salt': salt,
          'kdf_params': {
            'memoryKiB': 65536,
            'iterations': 3,
            'parallelism': 1,
            'hashLength': 32,
          },
          'wrap_alg': 'aes-256-gcm',
          'amk_nonce': 'bm9uY2UtYmFzZTY0',
          'amk_cipher_text': cipher,
          'amk_mac': 'bWFjLWJhc2U2NA==',
          if (previousVersion != null) 'previous_version': previousVersion,
          if (rotatedAt != null) 'rotated_at': rotatedAt,
        };

    test('password-change rewrap allowed for same version (ciphertext-only)',
        () async {
      final put1 = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(version: 1, salt: 'salt1', cipher: 'c1'));
      expect(put1['status'], 200);

      // Same version, different wrapped material/KDF salt (simulates password change rewrap).
      final put2 = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(version: 1, salt: 'salt2', cipher: 'c2-rewrapped'));
      expect(put2['status'], 200);
      final body = put2['body'] as Map<String, dynamic>;
      expect(body['version'], 1);
      expect(body['kdf_salt'], 'salt2');
      expect(body['amk_cipher_text'], 'c2-rewrapped');
      expect(body.containsKey('previous_version'), isFalse);

      final get =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenA);
      expect((get['body'] as Map<String, dynamic>)['amk_cipher_text'],
          'c2-rewrapped');
    });

    test('rotation requires version+1 and records previous_version/rotated_at',
        () async {
      final put1 = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: bundle(version: 1, cipher: 'v1'));
      expect(put1['status'], 200);

      final rotate = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(
              version: 2,
              cipher: 'v2',
              previousVersion: 1,
              rotatedAt: '2026-02-01T00:00:00.000Z'));
      expect(rotate['status'], 200);
      final body = rotate['body'] as Map<String, dynamic>;
      expect(body['version'], 2);
      expect(body['previous_version'], 1);
      expect(body['rotated_at'], '2026-02-01T00:00:00.000Z');
      expect(body['amk_cipher_text'], 'v2');

      // Rewrap after rotation keeps rotation metadata.
      final rewrap = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(version: 2, cipher: 'v2-rewrapped', salt: 'newsalt'));
      expect(rewrap['status'], 200);
      final r = rewrap['body'] as Map<String, dynamic>;
      expect(r['version'], 2);
      expect(r['previous_version'], 1);
      expect(r['rotated_at'], '2026-02-01T00:00:00.000Z');
      expect(r['amk_cipher_text'], 'v2-rewrapped');
    });

    test('rejects version downgrade and invalid rotation', () async {
      await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: bundle(version: 1, cipher: 'v1'));
      final rot = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(version: 2, cipher: 'v2', previousVersion: 1));
      expect(rot['status'], 200);

      final downgrade = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: bundle(version: 1, cipher: 'v1'));
      expect(downgrade['status'], 409);
      expect((downgrade['body'] as Map<String, dynamic>)['code'],
          'version_conflict');

      final skip = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: bundle(version: 4, cipher: 'v4'));
      expect(skip['status'], 400);

      final badPrev = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: bundle(version: 3, cipher: 'v3', previousVersion: 1));
      expect(badPrev['status'], 400);
    });

    test('rejects raw secret fields in bundle payload', () async {
      final res = await app
          .requestJson('PUT', '/api/keys/bundle', bearerToken: tokenA, body: {
        ...bundle(),
        'kek': 'raw-secret',
      });
      expect(res['status'], 400);
      expect((res['body'] as Map<String, dynamic>)['error'],
          contains('Forbidden'));
    });
  });
}
