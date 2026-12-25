import 'package:shelf/shelf.dart';

import '../http.dart';

/// Simple in-memory fixed-window rate limiter (scaffold hardening).
/// Not distributed; suitable for single-process dev/small deployments.
/// Keyed by client IP (X-Forwarded-For first hop) + route bucket.
class RateLimiter {
  RateLimiter({required this.maxRequests, required this.window});

  final int maxRequests;
  final Duration window;
  final Map<String, _Bucket> _buckets = <String, _Bucket>{};
  DateTime _lastSweep = DateTime.now().toUtc();

  Middleware middleware() {
    return (Handler innerHandler) {
      return (Request request) async {
        if (request.method == 'OPTIONS') return innerHandler(request);
        final key = _keyFor(request);
        final now = DateTime.now().toUtc();
        _maybeSweep(now);
        final bucket = _buckets.putIfAbsent(key, () => _Bucket(now));
        if (now.difference(bucket.windowStart) >= window) {
          bucket.windowStart = now;
          bucket.count = 0;
        }
        bucket.count++;
        if (bucket.count > maxRequests) {
          final retryAfter =
              window.inSeconds - now.difference(bucket.windowStart).inSeconds;
          return jsonResponse(
            {
              'error': 'Too many requests',
              'retryAfterSeconds': retryAfter.clamp(1, window.inSeconds),
            },
            statusCode: 429,
            headers: {
              'retry-after': '${retryAfter.clamp(1, window.inSeconds)}',
            },
          );
        }
        return innerHandler(request);
      };
    };
  }

  String _keyFor(Request request) {
    final xff = request.headers['x-forwarded-for'];
    String ip = 'unknown';
    if (xff != null && xff.trim().isNotEmpty) {
      ip = xff.split(',').first.trim();
    } else {
      // Shelf doesn't expose remote IP portably; use user-agent + auth bucket fallback.
      ip = request.headers['x-real-ip']?.trim().isNotEmpty == true
          ? request.headers['x-real-ip']!.trim()
          : 'local';
    }
    // Bucket by method + top-level path to avoid one endpoint starving others.
    final path = request.url.path;
    final bucketPath = path.startsWith('api/auth')
        ? 'auth'
        : path.startsWith('api/encryptboxes') || path.startsWith('v1/sync')
            ? 'data'
            : 'other';
    return '$ip|$bucketPath';
  }

  void _maybeSweep(DateTime now) {
    if (now.difference(_lastSweep) < window) return;
    _lastSweep = now;
    _buckets.removeWhere((_, b) => now.difference(b.windowStart) > window * 2);
  }
}

class _Bucket {
  _Bucket(this.windowStart);
  DateTime windowStart;
  int count = 0;
}
