import 'dart:convert';

import 'package:http/http.dart' as http;

/// Ciphertext-only backend client.
///
/// IMPORTANT: This client must never send plaintext note bodies, PINs, or raw
/// decryption secret keys. Only ciphertext payloads + metadata are allowed.
class CottonApiClient {
  CottonApiClient({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? const String.fromEnvironment('COTTON_API_BASE_URL', defaultValue: 'http://127.0.0.1:3000');

  final http.Client _client;
  final String baseUrl;
  String? _token;
  String? _refreshToken;

  void setToken(String? token) => _token = token;
  void setRefreshToken(String? token) => _refreshToken = token;
  String? get refreshToken => _refreshToken;

  Map<String, String> _headers({bool jsonBody = false}) => {
        if (jsonBody) 'content-type': 'application/json',
        if (_token != null && _token!.isNotEmpty) 'authorization': 'Bearer $_token',
      };

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> register({required String username, required String password}) async {
    final res = await _client.post(
      _uri('/api/auth/register'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'username': username, 'password': password}),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> login({required String username, required String password}) async {
    final res = await _client.post(
      _uri('/api/auth/login'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'username': username, 'password': password}),
    );
    final data = _decode(res);
    final token = data['accessToken'] ?? data['token'];
    if (token is String) _token = token;
    final refresh = data['refreshToken'];
    if (refresh is String) _refreshToken = refresh;
    return data;
  }

  Future<void> logout() async {
    final res = await _client.post(
      _uri('/api/auth/logout'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'refreshToken': _refreshToken}),
    );
    _decode(res);
    _token = null;
    _refreshToken = null;
  }

  Future<bool> refreshSession() async {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) return false;
    final res = await _client.post(
      _uri('/api/auth/refresh'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'refreshToken': rt}),
    );
    if (res.statusCode >= 400) return false;
    final data = _decode(res);
    final token = data['accessToken'] ?? data['token'];
    if (token is String) _token = token;
    final refresh = data['refreshToken'];
    if (refresh is String) _refreshToken = refresh;
    return true;
  }

  /// Sends a ciphertext-only encryptbox payload.
  /// Payload MUST NOT contain plaintext/pin/secretKey.
  Future<Map<String, dynamic>> upsertEncryptBox(Map<String, dynamic> ciphertextPayload) async {
    _assertCiphertextOnly(ciphertextPayload);
    final id = ciphertextPayload['id'];
    final res = await _client.post(
      _uri('/api/encryptboxes'),
      headers: _headers(jsonBody: true),
      body: jsonEncode(ciphertextPayload),
    );
    // If already exists, fallback to PUT for idempotent sync.
    if (res.statusCode == 409 && id is String) {
      final put = await _client.put(
        _uri('/api/encryptboxes/$id'),
        headers: _headers(jsonBody: true),
        body: jsonEncode(ciphertextPayload),
      );
      return _decode(put);
    }
    return _decode(res);
  }

  Future<List<Map<String, dynamic>>> listEncryptBoxes() async {
    final res = await _client.get(_uri('/api/encryptboxes'), headers: _headers());
    final data = _decode(res);
    final items = (data['items'] as List?) ?? const [];
    return items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> getEncryptBox(String id) async {
    final res = await _client.get(_uri('/api/encryptboxes/$id'), headers: _headers());
    return _decode(res);
  }

  Future<void> deleteEncryptBox(String id) async {
    final res = await _client.delete(_uri('/api/encryptboxes/$id'), headers: _headers());
    _decode(res);
  }

  void _assertCiphertextOnly(Map<String, dynamic> payload) {
    const forbidden = {'plaintext', 'plainText', 'note', 'message', 'pin', 'secretKey', 'secret_key', 'key'};
    final hit = payload.keys.where(forbidden.contains).toList();
    if (hit.isNotEmpty) {
      throw ArgumentError('Refusing to send forbidden fields to backend: $hit');
    }
  }

  Map<String, dynamic> _decode(http.Response res) {
    final body = res.body.isEmpty ? <String, dynamic>{} : (jsonDecode(res.body) as Map<String, dynamic>);
    if (res.statusCode >= 400) {
      throw StateError('API ${res.statusCode}: ${body['error'] ?? res.body}');
    }
    return body;
  }

  void dispose() => _client.close();
}
