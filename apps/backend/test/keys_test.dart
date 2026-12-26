import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Key bundle (E2E envelope metadata)', () {
    late TestApp app;
    late String tokenA;
    late String tokenB;

    setUp(() async {
      app = TestApp.create();
      final a = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'user_a@example.com',
        'password': 'password123',
      });
      final b = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'user_b@example.com',
        'password': 'password123',
      });
      tokenA = (a['body'] as Map<String, dynamic>)['accessToken'] as String;
      tokenB = (b['body'] as Map<String, dynamic>)['accessToken'] as String;
    });

    tearDown(() {
      app.close();
    });

    Map<String, Object?> validBundle({int version = 1}) => {
          'version': version,
          'kdf_name': 'argon2id',
          'kdf_salt': 'c2FsdC1iYXNlNjQ=',
          'kdf_params': {
            'memoryKiB': 65536,
            'iterations': 3,
            'parallelism': 1,
            'hashLength': 32,
          },
          'wrap_alg': 'aes-256-gcm',
          'amk_nonce': 'bm9uY2UtYmFzZTY0',
          'amk_cipher_text': 'Y2lwaGVyLWJhc2U2NA==',
          'amk_mac': 'bWFjLWJhc2U2NA==',
        };

    test('GET returns 404 when no bundle exists', () async {
      final res =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenA);
      expect(res['status'], 404);
    });

    test('PUT then GET returns ciphertext-only bundle (no raw keys)', () async {
      final put = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: validBundle());
      expect(put['status'], 200);
      final putBody = put['body'] as Map<String, dynamic>;
      expect(putBody['version'], 1);
      expect(putBody['kdf_name'], 'argon2id');
      expect(putBody['kdf_salt'], 'c2FsdC1iYXNlNjQ=');
      expect(putBody['wrap_alg'], 'aes-256-gcm');
      expect(putBody['amk_nonce'], 'bm9uY2UtYmFzZTY0');
      expect(putBody['amk_cipher_text'], 'Y2lwaGVyLWJhc2U2NA==');
      expect(putBody['amk_mac'], 'bWFjLWJhc2U2NA==');
      expect(putBody['kdf_params'], isA<Map>());
      expect(putBody['created_at'], isA<String>());
      expect(putBody['updated_at'], isA<String>());
      for (final forbidden in const [
        'amk',
        'amk_raw',
        'masterKey',
        'dek',
        'secretKey',
        'password',
        'plaintext',
        'key'
      ]) {
        expect(putBody.containsKey(forbidden), isFalse, reason: forbidden);
      }

      final get =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenA);
      expect(get['status'], 200);
      final getBody = get['body'] as Map<String, dynamic>;
      expect(getBody['amk_cipher_text'], 'Y2lwaGVyLWJhc2U2NA==');
      expect(getBody['kdf_name'], 'argon2id');
    });

    test('bundle is per-user (ownership enforced)', () async {
      await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: validBundle());

      final getB =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenB);
      expect(getB['status'], 404);

      // B can create their own
      final putB = await app
          .requestJson('PUT', '/api/keys/bundle', bearerToken: tokenB, body: {
        ...validBundle(),
        'amk_cipher_text': 'Qi1jaXBoZXI=',
      });
      expect(putB['status'], 200);

      final getA =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenA);
      expect((getA['body'] as Map<String, dynamic>)['amk_cipher_text'],
          'Y2lwaGVyLWJhc2U2NA==');
      final getB2 =
          await app.requestJson('GET', '/api/keys/bundle', bearerToken: tokenB);
      expect((getB2['body'] as Map<String, dynamic>)['amk_cipher_text'],
          'Qi1jaXBoZXI=');
    });

    test('rejects forbidden raw key/secret fields', () async {
      for (final field in const [
        'amk',
        'amk_raw',
        'masterKey',
        'master_key',
        'dek',
        'dek_raw',
        'secretKey',
        'secret_key',
        'key',
        'password',
        'plaintext',
        'pin',
      ]) {
        final body = validBundle();
        body[field] = 'leak';
        final res = await app.requestJson('PUT', '/api/keys/bundle',
            bearerToken: tokenA, body: body);
        expect(res['status'], 400, reason: field);
        expect((res['body'] as Map<String, dynamic>)['error'],
            contains('Forbidden'),
            reason: field);
      }
    });

    test('rejects missing/invalid fields and unsupported algorithms', () async {
      final missing = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: {'version': 1, 'kdf_name': 'argon2id'});
      expect(missing['status'], 400);

      final badKdf = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA, body: {...validBundle(), 'kdf_name': 'md5'});
      expect(badKdf['status'], 400);

      final badWrap = await app.requestJson('PUT', '/api/keys/bundle',
          bearerToken: tokenA,
          body: {...validBundle(), 'wrap_alg': 'aes-128-ecb'});
      expect(badWrap['status'], 400);
    });

    test('requires auth', () async {
      final res = await app.requestJson('GET', '/api/keys/bundle');
      expect(res['status'], 401);
      final put =
          await app.requestJson('PUT', '/api/keys/bundle', body: validBundle());
      expect(put['status'], 401);
    });
  });

  group('Encryptbox envelope fields (ciphertext-only)', () {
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

    test('sync push/pull carries envelope fields and rejects raw key',
        () async {
      final push = await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          {
            'id': 'e1',
            'algorithm': 'xchacha20poly1305',
            'cipherText': [1, 2, 3],
            'nonce': [4, 5, 6],
            'mac': [7, 8, 9],
            'updatedAt': '2026-01-01T00:00:00.000Z',
            'keyVersion': 1,
            'dekWrapAlg': 'aes-256-gcm',
            'dekWrapNonce': 'bm9uY2U=',
            'dekWrapCipherText': 'Y2lwaGVy',
            'dekWrapMac': 'bWFj',
          }
        ],
      });
      expect(push['status'], 200);
      final body = push['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      final accepted = (body['accepted'] as List).first as Map<String, dynamic>;
      expect(accepted['keyVersion'], 1);
      expect(accepted['dekWrapAlg'], 'aes-256-gcm');
      expect(accepted['dekWrapNonce'], 'bm9uY2U=');
      expect(accepted['dekWrapCipherText'], 'Y2lwaGVy');
      expect(accepted['dekWrapMac'], 'bWFj');
      expect(accepted.containsKey('secretKey'), isFalse);

      final pull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final items = ((pull['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.single['dekWrapCipherText'], 'Y2lwaGVy');

      // Raw key rejected
      final bad = await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          {
            'id': 'e2',
            'algorithm': 'xchacha20poly1305',
            'cipherText': [1],
            'nonce': [2],
            'mac': [3],
            'updatedAt': '2026-01-01T00:00:00.000Z',
            'dek': 'raw-dek',
          }
        ],
      });
      final badBody = bad['body'] as Map<String, dynamic>;
      expect(badBody['ok'], isFalse);
      expect((badBody['errors'] as List), isNotEmpty);
    });
  });
}
