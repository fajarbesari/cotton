import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Body size limit', () {
    late TestApp app;

    setUp(() {
      // Very small limit for tests.
      app = TestApp.create(maxBodyBytes: 256);
    });

    tearDown(() {
      app.close();
    });

    test('returns 413 for oversized JSON body', () async {
      final hugePassword = 'a' * 400;
      final res = await app.requestJson(
        'POST',
        '/api/auth/register',
        body: {
          'username': 'alice@example.com',
          'password': hugePassword,
        },
      );

      expect(res['status'], 413);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['error'], 'Request body too large');
      expect(body['code'], 'payload_too_large');
    });

    test('allows body within limit', () async {
      final res = await app.requestJson(
        'POST',
        '/api/auth/register',
        body: {
          'username': 'alice@example.com',
          'password': 'password123',
        },
      );

      expect(res['status'], 201);
      expect((res['body'] as Map<String, dynamic>)['ok'], isTrue);
    });

    test('oversized raw body is rejected cleanly (413)', () async {
      final res = await app.requestRaw(
        'POST',
        '/api/auth/login',
        rawBody: '{"username":"a","password":"${'x' * 500}"}',
      );

      expect(res['status'], 413);
      expect(
          (res['body'] as Map<String, dynamic>)['code'], 'payload_too_large');
    });
  });

  group('Rate limiter', () {
    test('trustProxy=false ignores XFF (all requests share direct bucket)',
        () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 2, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        trustProxy: false,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      Map<String, String> login(String xff) {
        return {
          'x-forwarded-for': xff,
        };
      }

      final r1 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
        headers: login('1.2.3.4'),
      );
      final r2 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
        headers: login('5.6.7.8'),
      );
      final r3 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
        headers: login('9.9.9.9'),
      );

      // First two pass through to handler (401 from auth), third is rate-limited.
      expect(r1['status'], 401);
      expect(r2['status'], 401);
      expect(r3['status'], 429);
      final body = r3['body'] as Map<String, dynamic>;
      expect(body['error'], 'Too many requests');
      expect(body['code'], 'rate_limited');
      expect(body['retryAfterSeconds'], isA<int>());
      expect((r3['headers'] as Map<String, String>)['retry-after'], isNotNull);
    });

    test('trustProxy=true uses XFF for per-client keying', () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 2, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        trustProxy: true,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      Future<int> loginFrom(String ip) async {
        final res = await app.requestJson(
          'POST',
          '/api/auth/login',
          body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
          headers: {'x-forwarded-for': '$ip, 10.0.0.1'},
        );
        return res['status'] as int;
      }

      // IP A consumes its own auth bucket.
      expect(await loginFrom('1.1.1.1'), 401);
      expect(await loginFrom('1.1.1.1'), 401);
      expect(await loginFrom('1.1.1.1'), 429);

      // IP B has an independent bucket.
      expect(await loginFrom('2.2.2.2'), 401);
      expect(await loginFrom('2.2.2.2'), 401);
      expect(await loginFrom('2.2.2.2'), 429);
    });

    test('separate auth vs data limits (auth exhaustion does not block data)',
        () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 1, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 5, window: Duration(minutes: 1)),
        trustProxy: false,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      // Exhaust auth bucket (1 request).
      final auth1 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
      );
      expect(auth1['status'], 401);
      final auth2 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
      );
      expect(auth2['status'], 429);

      // Data/sync route uses separate bucket and should not be rate-limited.
      // Without auth token it will be 401 from requireAuth, but NOT 429 from limiter.
      final data = await app.requestJson('GET', '/api/sync/pull');
      expect(data['status'], 401);
      expect((data['body'] as Map<String, dynamic>)['error'],
          isNot('Too many requests'));

      // Also confirm /v1/sync path is classified as data bucket.
      final dataV1 = await app.requestJson('GET', '/v1/sync/pull');
      expect(dataV1['status'], 401);
      expect((dataV1['body'] as Map<String, dynamic>)['error'],
          isNot('Too many requests'));
    });

    test('trustProxy=false ignores X-Real-IP spoofing for keying', () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 1, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        trustProxy: false,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      final r1 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
        headers: {'x-real-ip': '1.2.3.4'},
      );
      final r2 = await app.requestJson(
        'POST',
        '/api/auth/login',
        body: {'username': 'nobody@example.com', 'password': 'wrongpass1'},
        headers: {'x-real-ip': '9.9.9.9'},
      );

      expect(r1['status'], 401);
      // Same "direct" client despite different X-Real-IP when trustProxy=false.
      expect(r2['status'], 429);
    });
  });

  group('Health readiness', () {
    test('/ready returns 200 when DB is ready', () async {
      final app = TestApp.create();
      addTearDown(app.close);

      final res = await app.requestJson('GET', '/ready');

      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['status'], 'ready');
      expect(body['service'], 'cotton-backend');
      expect(body['db'], 'ok');
    });

    test('/ready returns 503 when DB is not ready', () async {
      final app = TestApp.create();
      // Close DB to simulate unavailable/unready dependency.
      app.db.close();

      final res = await app.requestJson('GET', '/ready');

      expect(res['status'], 503);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['status'], 'not_ready');
      expect(body['db'], 'unavailable');
    });

    test('/health liveness still returns 200', () async {
      final app = TestApp.create();
      addTearDown(app.close);

      final res = await app.requestJson('GET', '/health');
      expect(res['status'], 200);
      expect((res['body'] as Map<String, dynamic>)['status'], 'ok');
    });
  });
}
