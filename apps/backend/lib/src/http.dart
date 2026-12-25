import 'dart:convert';

import 'package:shelf/shelf.dart';

Response jsonResponse(Object body,
    {int statusCode = 200, Map<String, String>? headers}) {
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

/// Reads and decodes a JSON object body. Returns null for an empty body.
/// Throws [FormatException] if the body is non-empty but not a JSON object.
Future<Map<String, dynamic>?> readJsonBody(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) return null;
  final decoded = jsonDecode(body);
  if (decoded is Map<String, dynamic>) return decoded;
  throw const FormatException('JSON body must be an object');
}
