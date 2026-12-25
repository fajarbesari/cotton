import 'dart:math';

import 'package:shelf/shelf.dart';

/// Request context key storing the request id for this request.
const String requestIdContextKey = 'cotton.requestId';

final Random _rng = Random.secure();

String _newRequestId() {
  final bytes = List<int>.generate(12, (_) => _rng.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Minimal request-id middleware.
///
/// - Reuses a safe inbound `X-Request-Id` when present (short, ascii-ish),
///   otherwise generates one.
/// - Stores it in request context and returns it as `X-Request-Id` header.
/// - Does not log secrets/ciphertext/token material.
Middleware requestIdMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      final inbound = request.headers['x-request-id'];
      final requestId =
          _isSafeRequestId(inbound) ? inbound!.trim() : _newRequestId();
      final next = request.change(context: {
        ...request.context,
        requestIdContextKey: requestId,
      });
      final response = await innerHandler(next);
      return response.change(headers: {
        'x-request-id': requestId,
      });
    };
  };
}

bool _isSafeRequestId(String? value) {
  if (value == null) return false;
  final v = value.trim();
  if (v.isEmpty || v.length > 128) return false;
  return RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(v);
}
