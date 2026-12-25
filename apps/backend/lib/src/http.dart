import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';

/// Default max JSON request body size (256 KiB). Can be overridden per-request
/// via [maxBodyBytesContextKey] or per-call via [readJsonBody].
const int defaultMaxJsonBodyBytes = 256 * 1024;

/// Request context key for the configured max JSON body size (int bytes).
const String maxBodyBytesContextKey = 'cotton.maxBodyBytes';

class PayloadTooLargeException implements Exception {
  const PayloadTooLargeException(this.maxBytes);
  final int maxBytes;

  @override
  String toString() => 'PayloadTooLargeException(maxBytes: $maxBytes)';
}

Response jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, String>? headers,
}) {
  return Response(
    statusCode,
    body: jsonEncode(body),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      ...?headers,
    },
  );
}

Response notImplemented(String todo) =>
    jsonResponse({'error': 'Not implemented', 'todo': todo}, statusCode: 501);

Response badRequest(String message) =>
    jsonResponse({'error': message}, statusCode: 400);

Response payloadTooLarge([String? message]) => jsonResponse(
      {
        'error': message ?? 'Request body too large',
        'code': 'payload_too_large',
      },
      statusCode: 413,
    );

int _maxBodyBytes(Request request, int? maxBytes) {
  if (maxBytes != null) return maxBytes;
  final ctx = request.context[maxBodyBytesContextKey];
  if (ctx is int && ctx > 0) return ctx;
  return defaultMaxJsonBodyBytes;
}

/// Reads and decodes a JSON object body. Returns null for an empty body.
///
/// Enforces a max body size (default [defaultMaxJsonBodyBytes]).
/// Throws [PayloadTooLargeException] when the body exceeds the limit.
/// Throws [FormatException] if the body is non-empty but not a JSON object.
Future<Map<String, dynamic>?> readJsonBody(
  Request request, {
  int? maxBytes,
}) async {
  final limit = _maxBodyBytes(request, maxBytes);

  // Fast reject when Content-Length is known.
  final contentLength = request.contentLength;
  if (contentLength != null && contentLength > limit) {
    throw PayloadTooLargeException(limit);
  }

  final builder = BytesBuilder(copy: false);
  await for (final chunk in request.read()) {
    builder.add(chunk);
    if (builder.length > limit) {
      throw PayloadTooLargeException(limit);
    }
  }
  final bytes = builder.takeBytes();
  if (bytes.isEmpty) return null;

  final String body;
  try {
    body = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Request body must be valid UTF-8 JSON');
  }
  if (body.trim().isEmpty) return null;

  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    throw const FormatException('Request body must be valid JSON');
  }
  if (decoded is Map<String, dynamic>) return decoded;
  throw const FormatException('JSON body must be an object');
}

/// Middleware that injects [maxBytes] into request context for [readJsonBody].
Middleware bodyLimitMiddleware({required int maxBytes}) {
  return (Handler innerHandler) {
    return (Request request) async {
      // Early reject for obvious oversized payloads (Content-Length).
      final contentLength = request.contentLength;
      if (contentLength != null && contentLength > maxBytes) {
        return payloadTooLarge();
      }
      final next = request.change(context: {
        ...request.context,
        maxBodyBytesContextKey: maxBytes,
      });
      return innerHandler(next);
    };
  };
}
