import 'package:shelf/shelf.dart';

import '../http.dart';
import 'rate_limit_store.dart';

export 'rate_limit_store.dart';

class RateBucketPolicy {
  const RateBucketPolicy({required this.maxRequests, required this.window});

  final int maxRequests;
  final Duration window;
}

/// Fixed-window rate limiter with pluggable storage.
///
/// - Trust-proxy-aware client IP extraction: XFF/X-Real-IP are used only when
///   [trustProxy] is true. Otherwise the client is treated as "direct".
/// - Separate policy buckets for auth vs sync/data vs other.
/// - Default store is in-memory (single process). Use [RedisRateLimitStore]
///   for multi-instance-safe counters.
class RateLimiter {
  RateLimiter({
    required RateBucketPolicy defaultPolicy,
    RateBucketPolicy? authPolicy,
    RateBucketPolicy? dataPolicy,
    this.trustProxy = false,
    RateLimitStore? store,
    this.keyPrefix = 'cotton:rl',
    this.failOpenOnStoreError = true,
    this.onStoreError,
  })  : defaultPolicy = defaultPolicy,
        authPolicy = authPolicy ?? defaultPolicy,
        dataPolicy = dataPolicy ?? defaultPolicy,
        store = store ?? InMemoryRateLimitStore();

  final RateBucketPolicy defaultPolicy;
  final RateBucketPolicy authPolicy;
  final RateBucketPolicy dataPolicy;
  final bool trustProxy;
  final RateLimitStore store;
  final String keyPrefix;
  final bool failOpenOnStoreError;
  final void Function(Object error)? onStoreError;

  Middleware middleware() {
    return (Handler innerHandler) {
      return (Request request) async {
        if (request.method == 'OPTIONS') return innerHandler(request);

        final bucketName = _bucketNameFor(request);
        final policy = _policyFor(bucketName);
        final ip = _clientIp(request);
        final key = '$keyPrefix|$ip|$bucketName';
        final now = DateTime.now().toUtc();

        final RateLimitHit hit;
        try {
          hit = await store.hit(key, policy.window);
        } catch (e) {
          onStoreError?.call(e);
          if (failOpenOnStoreError) {
            // Availability-first fallback; error is surfaced via onStoreError.
            return innerHandler(request);
          }
          return jsonResponse(
            {
              'error': 'Rate limiter unavailable',
              'code': 'rate_limiter_unavailable',
            },
            statusCode: 503,
          );
        }

        if (hit.count > policy.maxRequests) {
          final elapsed = now.difference(hit.windowStart).inSeconds;
          final retryAfter = (policy.window.inSeconds - elapsed)
              .clamp(1, policy.window.inSeconds);
          return jsonResponse(
            {
              'error': 'Too many requests',
              'code': 'rate_limited',
              'retryAfterSeconds': retryAfter,
            },
            statusCode: 429,
            headers: {
              'retry-after': '$retryAfter',
            },
          );
        }
        return innerHandler(request);
      };
    };
  }

  RateBucketPolicy _policyFor(String bucketName) {
    switch (bucketName) {
      case 'auth':
        return authPolicy;
      case 'data':
        return dataPolicy;
      default:
        return defaultPolicy;
    }
  }

  String _clientIp(Request request) {
    if (trustProxy) {
      final xff = request.headers['x-forwarded-for'];
      if (xff != null && xff.trim().isNotEmpty) {
        final first = xff.split(',').first.trim();
        if (first.isNotEmpty) return first;
      }
      final xRealIp = request.headers['x-real-ip'];
      if (xRealIp != null && xRealIp.trim().isNotEmpty) {
        return xRealIp.trim();
      }
    }
    // Shelf doesn't expose remote IP portably across handlers; without a trusted
    // proxy header there is no safe client IP to use.
    return 'direct';
  }

  String _bucketNameFor(Request request) {
    final path = request.url.path; // no leading slash
    if (path.startsWith('api/auth') || path.startsWith('v1/auth')) {
      return 'auth';
    }
    if (path.startsWith('api/encryptboxes') ||
        path.startsWith('api/sync') ||
        path.startsWith('v1/sync') ||
        path.startsWith('v1/encryptboxes')) {
      return 'data';
    }
    return 'other';
  }

  Future<void> close() => store.close();
}
