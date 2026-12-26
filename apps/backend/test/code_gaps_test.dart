import 'package:cotton_backend/src/middleware/cors.dart';
import 'package:cotton_backend/src/middleware/request_id.dart';
import 'package:cotton_backend/src/middleware/security_headers.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Encryptbox CRUD ownership/envelope', () {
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

    tearDown(() => app.close());

    Map<String, Object?> box({
      required String id,
      List<int> cipherText = const [1, 2, 3],
      String updatedAt = '2026-01-01T00:00:00.000Z',
    }) {
      return {
        'id': id,
        'algorithm': 'xchacha20poly1305',
        'cipherText': cipherText,
        'nonce': [4, 5, 6],
        'mac': [7, 8, 9],
        'updatedAt': updatedAt,
        'keyVersion': 1,
        'dekWrapAlg': 'aes-256-gcm',
        'dekWrapNonce': 'bm9uY2U=',
        'dekWrapCipherText': 'Y2lwaGVy',
        'dekWrapMac': 'bWFj',
      };
    }

    test('POST does not overwrite another user\'s record (ownership guard)',
        () async {
      final a = await app.requestJson('POST', '/api/encryptboxes',
          bearerToken: tokenA, body: box(id: 'same-id', cipherText: [10]));
      expect(a['status'], 201);

      final b = await app.requestJson('POST', '/api/encryptboxes',
          bearerToken: tokenB, body: box(id: 'same-id', cipherText: [99]));
      expect(b['status'], 409);
      final bBody = b['body'] as Map<String, dynamic>;
      expect(bBody['code'], 'ownership_conflict');

      // A's record remains unchanged.
      final getA = await app.requestJson('GET', '/api/encryptboxes/same-id',
          bearerToken: tokenA);
      expect(getA['status'], 200);
      expect((getA['body'] as Map<String, dynamic>)['cipherText'], [10]);

      // B cannot read it.
      final getB = await app.requestJson('GET', '/api/encryptboxes/same-id',
          bearerToken: tokenB);
      expect(getB['status'], 404);
    });

    test('DELETE soft-delete preserves envelope fields in stored record',
        () async {
      final created = await app.requestJson('POST', '/api/encryptboxes',
          bearerToken: tokenA, body: box(id: 'del1'));
      expect(created['status'], 201);

      final del = await app.requestJson('DELETE', '/api/encryptboxes/del1',
          bearerToken: tokenA);
      expect(del['status'], 200);
      final delBody = del['body'] as Map<String, dynamic>;
      expect(delBody['ok'], isTrue);
      expect(delBody['deletedAt'], isA<String>());

      // Fetch via sync pull (includes tombstones) to verify envelope preserved.
      final pull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final items = ((pull['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items, hasLength(1));
      final rec = items.single;
      expect(rec['id'], 'del1');
      expect(rec['deletedAt'], isA<String>());
      expect(rec['keyVersion'], 1);
      expect(rec['dekWrapAlg'], 'aes-256-gcm');
      expect(rec['dekWrapNonce'], 'bm9uY2U=');
      expect(rec['dekWrapCipherText'], 'Y2lwaGVy');
      expect(rec['dekWrapMac'], 'bWFj');
    });

    test('GET/PUT/DELETE reject invalid id format', () async {
      final badId = 'bad%20id';
      final get = await app.requestJson('GET', '/api/encryptboxes/$badId',
          bearerToken: tokenA);
      expect(get['status'], 400);
      final put = await app.requestJson('PUT', '/api/encryptboxes/$badId',
          bearerToken: tokenA, body: box(id: 'x'));
      expect(put['status'], 400);
      final del = await app.requestJson('DELETE', '/api/encryptboxes/$badId',
          bearerToken: tokenA);
      expect(del['status'], 400);
    });
  });

  group('Session list dedupe', () {
    test('lists one entry per logical session after refresh', () async {
      final app = TestApp.create();
      addTearDown(app.close);

      final reg = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'alice@example.com',
        'password': 'password123',
        'deviceId': 'd1',
      });
      final regBody = reg['body'] as Map<String, dynamic>;
      final refresh = regBody['refreshToken'] as String;

      final refreshed =
          await app.requestJson('POST', '/api/auth/refresh', body: {
        'refreshToken': refresh,
      });
      expect(refreshed['status'], 200);
      final access2 =
          (refreshed['body'] as Map<String, dynamic>)['accessToken'] as String;

      final sessions = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: access2);
      expect(sessions['status'], 200);
      final items =
          ((sessions['body'] as Map<String, dynamic>)['items'] as List);
      // Same logical session id; should not be duplicated after refresh.
      expect(items, hasLength(1));
      final s = items.single as Map<String, dynamic>;
      expect(s['isCurrent'], isTrue);
      expect(s['isActive'], isTrue);
      expect(s['deviceId'], 'd1');
    });
  });

  group('Sync cursor validation', () {
    test('rejects invalid sinceId', () async {
      final app = TestApp.create();
      addTearDown(app.close);
      final reg = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'u@example.com',
        'password': 'password123',
      });
      final token =
          (reg['body'] as Map<String, dynamic>)['accessToken'] as String;

      final res = await app.requestJson(
        'GET',
        '/api/sync/pull?since=2026-01-01T00:00:00.000Z&sinceId=bad%20id',
        bearerToken: token,
      );
      expect(res['status'], 400);
      expect(
          (res['body'] as Map<String, dynamic>)['error'], contains('sinceId'));
    });
  });

  group('CORS/security/request-id middleware', () {
    test('CORS exposes X-Request-Id and blocks disallowed origin preflight',
        () async {
      final pipeline = const Pipeline()
          .addMiddleware(requestIdMiddleware())
          .addMiddleware(securityHeadersMiddleware())
          .addMiddleware(
              corsMiddleware(allowedOrigins: const ['https://app.example.com']))
          .addHandler((Request req) => Response.ok('{"ok":true}',
              headers: {'content-type': 'application/json'}));

      final preflight = Request(
          'OPTIONS', Uri.parse('http://localhost/api/auth/login'),
          headers: {
            'origin': 'https://evil.example.com',
            'access-control-request-method': 'POST',
          });
      final preflightRes = await pipeline(preflight);
      expect(preflightRes.statusCode, 403);

      final ok = Request('GET', Uri.parse('http://localhost/health'), headers: {
        'origin': 'https://app.example.com',
      });
      final okRes = await pipeline(ok);
      expect(okRes.statusCode, 200);
      expect(okRes.headers['access-control-allow-origin'],
          'https://app.example.com');
      expect(okRes.headers['access-control-expose-headers'],
          contains('X-Request-Id'));
      expect(okRes.headers['x-request-id'], isNotEmpty);
      expect(okRes.headers['x-content-type-options'], 'nosniff');
      expect(okRes.headers['x-frame-options'], 'DENY');
      expect(okRes.headers['referrer-policy'], 'no-referrer');
      expect(okRes.headers['cache-control'], 'no-store');
    });

    test('request-id middleware preserves safe inbound id', () async {
      final pipeline = const Pipeline()
          .addMiddleware(requestIdMiddleware())
          .addHandler((_) => Response.ok('ok'));
      final res = await pipeline(Request(
          'GET', Uri.parse('http://localhost/health'),
          headers: {'x-request-id': 'req-123_ABC'}));
      expect(res.headers['x-request-id'], 'req-123_ABC');
    });
  });
}
