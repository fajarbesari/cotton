import 'package:shelf/shelf.dart';

/// Small security-headers middleware for the JSON API.
///
/// - nosniff: prevent MIME sniffing
/// - DENY framing
/// - no-referrer: avoid leaking paths/tokens in referrers
/// - no-store: prevent caching of auth/sync/API responses
Middleware securityHeadersMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      final response = await innerHandler(request);
      return response.change(headers: {
        'x-content-type-options': 'nosniff',
        'x-frame-options': 'DENY',
        'referrer-policy': 'no-referrer',
        'cache-control': 'no-store',
      });
    };
  };
}
