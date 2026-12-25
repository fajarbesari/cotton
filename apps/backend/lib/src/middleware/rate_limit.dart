import 'package:shelf/shelf.dart';

import '../http.dart';

class RateBucketPolicy {
  const RateBucketPolicy({required this.maxRequests, required this.window});

  final int maxRequests;
  final Duration window;
}

/// Simple in-memory fixed-window rate limiter (single-process).
///
/// - Trust-proxy-aware client IP extraction: XFF/X-Real-IP are used only when
///   [trustProxy] is true. Otherwise the client is treated as "direct".
/// - Separate policy buckets for auth vs sync/data vs other.
/// - Not distributed; suitable for single-node dev/small deployments.
class RateLimiter {
  RateLimiter({
    required RateBucketPolicy defaultPolicy,
    RateBucketPolicy? authPolicy,
    RateBucketPolicy? dataPolicy,
    this.trustProxy = false,
  })  : defaultPolicy = defaultPolicy,
        authPolicy = authPolicy ?? defaultPolicy,
        dataPolicy = dataPolicy ?? defaultPolicy;

  final RateBucketPolicy defaultPolicy;
  final RateBucketPolicy authPolicy;
  final RateBucketPolicy dataPolicy;
  final bool trustProxy;

  final Map<String, _Bucket> _buckets = <String, _Bucket>{};
  DateTime _lastSweep = DateTime.now().toUtc();

  Middleware middleware() {
    return (Handler innerHandler) {
      return (Request request) async {
        if (request.method == 'OPTIONS') return innerHandler(request);

        final bucketName = _bucketNameFor(request);
        final policy = _policyFor(bucketName);
        final ip = _clientIp(request);
        final key = '$ip|$bucketName';
        final now = DateTime.now().toUtc();
        _maybeSweep(now);

        final bucket = _buckets.putIfAbsent(key, () => _Bucket(now));
        if (now.difference(bucket.windowStart) >= policy.window) {
          bucket.windowStart = now;
          bucket.count = 0;
        }
        bucket.count++;

        if (bucket.count > policy.maxRequests) {
          final elapsed = now.difference(bucket.windowStart).inSeconds;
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

  void _maybeSweep(DateTime now) {
    // Sweep at the longest configured window interval.
    final maxWindow = [
      defaultPolicy.window,
      authPolicy.window,
      dataPolicy.window,
    ].reduce((a, b) => a >= b ? a : b);
    if (now.difference(_lastSweep) < maxWindow) return;
    _lastSweep = now;
    _buckets.removeWhere((_, b) => now.difference(b.windowStart) > maxWindow * 2);
  }
}

class _Bucket {
  _Bucket(this.windowStart);
  DateTime windowStart;
  int count = 0;
}
