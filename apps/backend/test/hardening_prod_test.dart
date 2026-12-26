import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/metrics.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Metrics endpoint', () {
    test('returns safe counters and counts status codes', () async {
      final metrics = AppMetrics();
      final app = TestApp.create(metrics: metrics);
      addTearDown(app.close);

      // 401 (missing auth)
      final unauth = await app.requestJson('GET', '/api/sync/pull');
      expect(unauth['status'], 401);

      // 404
      final missing = await app.requestJson('GET', '/nope');
      expect(missing['status'], 404);

      final res = await app.requestJson('GET', '/metrics');
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['status'], 'ok');
      final m = body['metrics'] as Map<String, dynamic>;
      expect(m['requests_total'], greaterThanOrEqualTo(2));
      expect(m['responses_401'], greaterThanOrEqualTo(1));
      expect(m['responses_404'], greaterThanOrEqualTo(1));
      expect(m['responses_4xx'], greaterThanOrEqualTo(2));
      // No secrets/tokens in metrics payload.
      expect(body.toString().contains('Bearer'), isFalse);
      expect(body.toString().contains('password'), isFalse);
    });

    test('can be protected by METRICS_TOKEN', () async {
      final metrics = AppMetrics();
      final app =
          TestApp.create(metrics: metrics, metricsToken: 'secret-metrics');
      addTearDown(app.close);

      final noAuth = await app.requestJson('GET', '/metrics');
      expect(noAuth['status'], 401);

      final bad = await app.requestJson('GET', '/metrics',
          headers: {'authorization': 'Bearer wrong'});
      expect(bad['status'], 401);

      final ok = await app.requestJson('GET', '/metrics',
          headers: {'authorization': 'Bearer secret-metrics'});
      expect(ok['status'], 200);
      expect(
          ((ok['body'] as Map<String, dynamic>)['metrics']
              as Map)['requests_total'],
          isA<int>());
    });

    test('counts sync push conflicts as named safe counter', () async {
      final metrics = AppMetrics();
      final app = TestApp.create(metrics: metrics);
      addTearDown(app.close);

      final reg = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'met_user@example.com',
        'password': 'password123',
      });
      final token =
          (reg['body'] as Map<String, dynamic>)['accessToken'] as String;

      Future<void> push(String id, String updatedAt, List<int> cipher) async {
        final res = await app
            .requestJson('POST', '/api/sync/push', bearerToken: token, body: {
          'items': [
            {
              'id': id,
              'algorithm': 'xchacha20poly1305',
              'cipherText': cipher,
              'nonce': [1],
              'mac': [2],
              'updatedAt': updatedAt,
            }
          ]
        });
        expect(res['status'], 200);
      }

      await push('c1', '2026-01-01T00:00:00.000Z', [1]);
      // Older timestamp => conflict
      await push('c1', '2025-01-01T00:00:00.000Z', [9]);

      final m = await app.requestJson('GET', '/metrics');
      final body = (m['body'] as Map<String, dynamic>)['metrics']
          as Map<String, dynamic>;
      expect(body['named']['sync_push_conflicts'], greaterThanOrEqualTo(1));
      expect(body['named']['sync_push_accepted'], greaterThanOrEqualTo(1));
    });
  });

  group('Rate limit store behavior', () {
    test('in-memory store counts within window', () async {
      final store = InMemoryRateLimitStore();
      final a = await store.hit('k', const Duration(seconds: 60));
      final b = await store.hit('k', const Duration(seconds: 60));
      expect(a.count, 1);
      expect(b.count, 2);
      expect(a.windowStart, b.windowStart);
      await store.close();
    });

    test('rate limiter fails open when store throws (configurable)', () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 1, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        store: _ThrowingStore(),
        failOpenOnStoreError: true,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      // Would be limited by policy if store worked; but store throws => fail open.
      final r1 = await app.requestJson('POST', '/api/auth/login',
          body: {'username': 'nobody@example.com', 'password': 'wrongpass1'});
      final r2 = await app.requestJson('POST', '/api/auth/login',
          body: {'username': 'nobody@example.com', 'password': 'wrongpass1'});
      expect(r1['status'], 401);
      expect(r2['status'], 401);
    });

    test('rate limiter fails closed when configured', () async {
      final limiter = RateLimiter(
        defaultPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        authPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        dataPolicy: const RateBucketPolicy(
            maxRequests: 100, window: Duration(minutes: 1)),
        store: _ThrowingStore(),
        failOpenOnStoreError: false,
      );
      final app = TestApp.create(rateLimiter: limiter);
      addTearDown(app.close);

      final res = await app.requestJson('POST', '/api/auth/login',
          body: {'username': 'nobody@example.com', 'password': 'wrongpass1'});
      expect(res['status'], 503);
      expect((res['body'] as Map<String, dynamic>)['code'],
          'rate_limiter_unavailable');
    });
  });

  group('Config prod validation', () {
    test('rejects wildcard CORS in production', () {
      expect(
        () => AppConfig.fromEnv({
          'APP_ENV': 'production',
          'CORS_ORIGIN': '*',
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('requires REDIS_URL when RATE_LIMIT_STORE=redis', () {
      expect(
        () => AppConfig.fromEnv({
          'RATE_LIMIT_STORE': 'redis',
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts explicit CORS and redis config in production', () {
      final cfg = AppConfig.fromEnv({
        'APP_ENV': 'production',
        'CORS_ORIGIN': 'https://app.example.com',
        'RATE_LIMIT_STORE': 'redis',
        'REDIS_URL': 'redis://127.0.0.1:6379/0',
        'METRICS_TOKEN': 'tok',
      });
      expect(cfg.isProduction, isTrue);
      expect(cfg.rateLimitStore, 'redis');
      expect(cfg.corsOrigins, ['https://app.example.com']);
      expect(cfg.metricsToken, 'tok');
    });

    test('rejects invalid LOG_FORMAT / request timeout / redis url', () {
      expect(() => AppConfig.fromEnv({'LOG_FORMAT': 'yaml'}),
          throwsA(isA<FormatException>()));
      expect(() => AppConfig.fromEnv({'REQUEST_TIMEOUT_SECONDS': '-1'}),
          throwsA(isA<FormatException>()));
      expect(
          () => AppConfig.fromEnv(
              {'RATE_LIMIT_STORE': 'redis', 'REDIS_URL': 'http://nope'}),
          throwsA(isA<FormatException>()));
    });
  });
}

class _ThrowingStore implements RateLimitStore {
  @override
  String get name => 'throwing';

  @override
  Future<RateLimitHit> hit(String key, Duration window) async {
    throw StateError('store down');
  }

  @override
  Future<void> close() async {}
}
