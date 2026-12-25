import 'dart:convert';

import 'package:http/http.dart' as http;

/// Ciphertext-only backend client.
///
/// IMPORTANT: This client must never send plaintext note bodies, PINs, or raw
/// decryption secret keys. Only ciphertext payloads + metadata are allowed.
class CottonApiClient {
  CottonApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'COTTON_API_BASE_URL',
            defaultValue: 'http://127.0.0.1:3000',
          );

  final http.Client _client;
  final String baseUrl;
  String? _token;
  String? _refreshToken;
  String? _sessionId;

  void setToken(String? token) => _token = token;
  void setRefreshToken(String? token) => _refreshToken = token;
  void setSessionId(String? sessionId) => _sessionId = sessionId;
  String? get token => _token;
  String? get refreshToken => _refreshToken;
  String? get sessionId => _sessionId;
  bool get hasSession =>
      (_token != null && _token!.isNotEmpty) ||
      (_refreshToken != null && _refreshToken!.isNotEmpty);

  Map<String, String> _headers({bool jsonBody = false}) => {
    if (jsonBody) 'content-type': 'application/json',
    if (_token != null && _token!.isNotEmpty) 'authorization': 'Bearer $_token',
  };

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> register({
    required String username,
    required String password,
    String? deviceId,
    String? deviceName,
  }) async {
    final res = await _client.post(
      _uri('/api/auth/register'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({
        'username': username,
        'password': password,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceName != null) 'deviceName': deviceName,
      }),
    );
    final data = _decode(res);
    _captureAuth(data);
    return data;
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    String? deviceId,
    String? deviceName,
  }) async {
    final res = await _client.post(
      _uri('/api/auth/login'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({
        'username': username,
        'password': password,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceName != null) 'deviceName': deviceName,
      }),
    );
    final data = _decode(res);
    _captureAuth(data);
    return data;
  }

  Future<void> logout() async {
    try {
      final res = await _client.post(
        _uri('/api/auth/logout'),
        headers: _headers(jsonBody: true),
        body: jsonEncode({
          if (_refreshToken != null) 'refreshToken': _refreshToken,
        }),
      );
      if (res.statusCode < 400) {
        _decode(res);
      }
    } finally {
      _token = null;
      _refreshToken = null;
      _sessionId = null;
    }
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
    _captureAuth(data);
    return _token != null && _token!.isNotEmpty;
  }

  Future<List<Map<String, dynamic>>> listSessions() async {
    final res = await _authorizedGet('/api/auth/sessions');
    final data = _decode(res);
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> revokeCurrentSession() async {
    final res = await _authorizedPost('/api/auth/sessions/revoke-current', {});
    _decode(res);
  }

  Future<void> revokeAllSessions() async {
    final res = await _authorizedPost('/api/auth/sessions/revoke-all', {});
    _decode(res);
  }

  Future<void> revokeSession(String id) async {
    final res = await _authorizedPost('/api/auth/sessions/$id/revoke', {});
    _decode(res);
  }

  /// Sends a ciphertext-only encryptbox payload.
  /// Payload MUST NOT contain plaintext/pin/secretKey.
  Future<Map<String, dynamic>> upsertEncryptBox(
    Map<String, dynamic> ciphertextPayload,
  ) async {
    _assertCiphertextOnly(ciphertextPayload);
    final id = ciphertextPayload['id'];
    final res = await _authorizedPost('/api/encryptboxes', ciphertextPayload);
    // If already exists, fallback to PUT for idempotent sync.
    if (res.statusCode == 409 && id is String) {
      final put = await _authorizedPut('/api/encryptboxes/$id', ciphertextPayload);
      return _decode(put);
    }
    return _decode(res);
  }

  Future<List<Map<String, dynamic>>> listEncryptBoxes({
    int limit = 200,
    int offset = 0,
  }) async {
    final res = await _authorizedGet(
      '/api/encryptboxes?limit=$limit&offset=$offset',
    );
    final data = _decode(res);
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> getEncryptBox(String id) async {
    final res = await _authorizedGet('/api/encryptboxes/$id');
    return _decode(res);
  }

  Future<void> deleteEncryptBox(String id) async {
    final res = await _authorizedDelete('/api/encryptboxes/$id');
    _decode(res);
  }

  /// Delta sync pull (ciphertext-only).
  Future<Map<String, dynamic>> pullSync({
    String? since,
    int limit = 100,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      if (since != null && since.isNotEmpty) 'since': since,
    };
    final uri = _uri('/v1/sync/pull').replace(queryParameters: query);
    final res = await _sendWithRefresh((_) => _client.get(uri, headers: _headers()));
    final data = _decode(res);
    _assertNoForbiddenInItems(data['items']);
    return data;
  }

  /// Delta sync push (ciphertext-only).
  Future<Map<String, dynamic>> pushSync(
    List<Map<String, dynamic>> items,
  ) async {
    for (final item in items) {
      _assertCiphertextOnly(item);
    }
    final res = await _authorizedPost('/v1/sync/push', {'items': items});
    final data = _decode(res);
    _assertNoForbiddenInItems(data['accepted']);
    _assertNoForbiddenInItems(data['conflicts'], nestedKey: 'server');
    return data;
  }

  void _captureAuth(Map<String, dynamic> data) {
    final token = data['accessToken'] ?? data['token'];
    if (token is String && token.isNotEmpty) _token = token;
    final refresh = data['refreshToken'];
    if (refresh is String && refresh.isNotEmpty) _refreshToken = refresh;
    final session = data['session'];
    if (session is Map && session['id'] is String) {
      _sessionId = session['id'] as String;
    }
  }

  Future<http.Response> _authorizedGet(String path) async {
    return _sendWithRefresh((_) => _client.get(_uri(path), headers: _headers()));
  }

  Future<http.Response> _authorizedDelete(String path) async {
    return _sendWithRefresh((_) => _client.delete(_uri(path), headers: _headers()));
  }

  Future<http.Response> _authorizedPost(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _sendWithRefresh(
      (_) => _client.post(
        _uri(path),
        headers: _headers(jsonBody: true),
        body: jsonEncode(body),
      ),
    );
  }

  Future<http.Response> _authorizedPut(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _sendWithRefresh(
      (_) => _client.put(
        _uri(path),
        headers: _headers(jsonBody: true),
        body: jsonEncode(body),
      ),
    );
  }

  Future<http.Response> _sendWithRefresh(
    Future<http.Response> Function(void _) send,
  ) async {
    var res = await send(null);
    if (res.statusCode != 401) return res;
    final refreshed = await refreshSession();
    if (!refreshed) return res;
    res = await send(null);
    return res;
  }

  void _assertCiphertextOnly(Map<String, dynamic> payload) {
    const forbidden = {
      'plaintext',
      'plainText',
      'note',
      'message',
      'pin',
      'secretKey',
      'secret_key',
      'key',
    };
    final hit = payload.keys.where(forbidden.contains).toList();
    if (hit.isNotEmpty) {
      throw ArgumentError('Refusing to send forbidden fields to backend: $hit');
    }
  }

  void _assertNoForbiddenInItems(dynamic items, {String? nestedKey}) {
    if (items is! List) return;
    const forbidden = {
      'plaintext',
      'plainText',
      'note',
      'message',
      'pin',
      'secretKey',
      'secret_key',
      'key',
    };
    for (final item in items) {
      if (item is! Map) continue;
      final map = nestedKey != null && item[nestedKey] is Map
          ? Map<String, dynamic>.from(item[nestedKey] as Map)
          : Map<String, dynamic>.from(item);
      final hit = map.keys.where(forbidden.contains).toList();
      if (hit.isNotEmpty) {
        throw StateError('Backend response contained forbidden fields: $hit');
      }
    }
  }

  Map<String, dynamic> _decode(http.Response res) {
    final body = res.body.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(res.body) as Map<String, dynamic>);
    if (res.statusCode >= 400) {
      throw StateError('API ${res.statusCode}: ${body['error'] ?? res.body}');
    }
    return body;
  }

  void dispose() => _client.close();
}
