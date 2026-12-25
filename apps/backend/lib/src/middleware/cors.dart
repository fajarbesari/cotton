import 'package:shelf/shelf.dart';

/// CORS middleware.
///
/// [allowedOrigins] may contain `*` (allow any origin) or one/more explicit
/// origins (e.g. `https://app.example.com`). When an explicit allowlist is
/// used, the matching request Origin is echoed back and `Vary: Origin` is set.
Middleware corsMiddleware({
  List<String> allowedOrigins = const ['*'],
  String? origin,
}) {
  final origins = origin != null ? [origin] : allowedOrigins;
  final allowAny = origins.any((o) => o == '*');
  final normalized =
      origins.map((o) => o.trim()).where((o) => o.isNotEmpty).toSet();

  return (Handler innerHandler) {
    return (Request request) async {
      final requestOrigin = request.headers['origin'];
      final String? allowOrigin;
      if (allowAny) {
        allowOrigin = '*';
      } else if (requestOrigin != null && normalized.contains(requestOrigin)) {
        allowOrigin = requestOrigin;
      } else {
        // Not an allowed browser origin. Do not emit allow-origin.
        allowOrigin = null;
      }

      final corsHeaders = <String, String>{
        if (allowOrigin != null) 'Access-Control-Allow-Origin': allowOrigin,
        'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
        'Access-Control-Allow-Headers':
            'Origin, Content-Type, Accept, Authorization, X-Request-Id',
        'Access-Control-Expose-Headers': 'X-Request-Id',
        'Access-Control-Max-Age': '600',
        if (!allowAny) 'Vary': 'Origin',
      };

      if (request.method == 'OPTIONS') {
        // Preflight: return 204 when origin is allowed or no origin header (non-browser).
        // If origin is present but not allowed, omit allow-origin and return 403.
        if (requestOrigin != null && allowOrigin == null) {
          return Response(
            403,
            body: '{"error":"CORS origin not allowed"}',
            headers: {
              'content-type': 'application/json; charset=utf-8',
              ...corsHeaders,
            },
          );
        }
        return Response(204, headers: corsHeaders);
      }

      final response = await innerHandler(request);
      // Preserve any existing Vary values.
      final existingVary = response.headers['vary'];
      final vary =
          (!allowAny) ? _mergeVary(existingVary, 'Origin') : existingVary;
      return response.change(headers: {
        ...corsHeaders,
        if (vary != null) 'Vary': vary,
      });
    };
  };
}

String _mergeVary(String? existing, String value) {
  if (existing == null || existing.trim().isEmpty) return value;
  final parts = existing
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.any((p) => p.toLowerCase() == value.toLowerCase())) return existing;
  parts.add(value);
  return parts.join(', ');
}
