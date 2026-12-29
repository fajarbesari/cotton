import 'dart:async';
import 'dart:convert';

import 'package:cotton/core/utils/email.dart';
import 'package:http/http.dart' as http;

class CottonApiException implements Exception {
  CottonApiException(this.statusCode, this.message, {this.body});

  final int statusCode;
  final String message;
  final Map<String, dynamic>? body;

  String? get errorCode {
    final b = body;
    if (b == null) return null;
    final code = b['code'] ?? b['errorCode'];
    return code is String ? code : null;
  }

  String? get errorText {
    final b = body;
    if (b == null) return null;
    final err = b['error'] ?? b['message'];
    return err is String ? err : null;
  }

  bool get isAuthFailure => statusCode == 401 || statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isServerError => statusCode >= 500 && statusCode < 600;

  @override
  String toString() => 'CottonApiException($statusCode): $message';
}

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
  Future<bool>? _refreshInFlight;

  /// Runs around each refresh, to save the new tokens and to keep other browser
  /// tabs from using the same refresh token.
  Future<bool> Function(Future<bool> Function() refresh)? refreshGuard;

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

  /// Who signs in. Accounts from before email sign-in have a plain username,
  /// and servers from before the `email` field read only `username`.
  Map<String, String> _identifier(String username) => {
    'email': ?normalizeEmail(username),
    'username': username,
  };

  /// The newest Android app the server offers, or null when it offers none.
  Future<({String version, int build, Uri url})?> latestAndroidApp() async {
    final res = await _client
        .get(_uri('/api/app/android/latest'))
        .timeout(const Duration(seconds: 10));
    // Servers from before this question ask for a sign-in instead.
    if (res.statusCode == 404 || res.statusCode == 401) return null;
    final data = _decode(res);
    return (
      version: data['version'] as String,
      build: data['build'] as int,
      url: Uri.parse(baseUrl).resolve(data['url'] as String),
    );
  }

  /// With [emailVerification], the backend may answer that it sent a code; see
  /// [verifyRegistration].
  Future<Map<String, dynamic>> register({
    required String username,
    required String password,
    bool emailVerification = false,
    String? deviceId,
    String? deviceName,
  }) async {
    final res = await _client.post(
      _uri('/api/auth/register'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({
        ..._identifier(username),
        'password': password,
        if (emailVerification) 'emailVerification': true,
        'deviceId': ?deviceId,
        'deviceName': ?deviceName,
      }),
    );
    final data = _decode(res);
    _captureAuth(data);
    return data;
  }

  Future<void> verifyRegistration({
    required String verificationId,
    required String code,
  }) async {
    final res = await _client.post(
      _uri('/api/auth/register/verify'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'verificationId': verificationId, 'code': code}),
    );
    _captureAuth(_decode(res));
  }

  Future<Map<String, dynamic>> resendRegistrationCode(
    String verificationId,
  ) async {
    final res = await _client.post(
      _uri('/api/auth/register/resend'),
      headers: _headers(jsonBody: true),
      body: jsonEncode({'verificationId': verificationId}),
    );
    return _decode(res);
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
        ..._identifier(username),
        'password': password,
        'deviceId': ?deviceId,
        'deviceName': ?deviceName,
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
      _clearSessionLocal();
    }
  }

  Future<bool> refreshSession() {
    final guard = refreshGuard;
    _refreshInFlight ??= (guard == null
            ? _doRefreshSession()
            : guard(_doRefreshSession))
        .whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  Future<bool> _doRefreshSession() async {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) {
      _clearSessionLocal();
      return false;
    }
    final http.Response res;
    try {
      res = await _client.post(
        _uri('/api/auth/refresh'),
        headers: _headers(jsonBody: true),
        body: jsonEncode({'refreshToken': rt}),
      );
    } catch (_) {
      // Transient network failure: keep refresh token for a later retry.
      return false;
    }
    if (res.statusCode >= 400) {
      // Auth failure or server rejection: clear local session consistently.
      // Do not call revoke endpoints (avoid replay-triggered self-revocation).
      if (_isDefinitiveRefreshFailure(res.statusCode)) {
        _clearSessionLocal();
      }
      return false;
    }
    final Map<String, dynamic> data;
    try {
      data = _decode(res);
    } catch (_) {
      _clearSessionLocal();
      return false;
    }
    _captureAuth(data);
    final ok = _token != null && _token!.isNotEmpty;
    if (!ok) {
      _clearSessionLocal();
    }
    return ok;
  }

  bool _isDefinitiveRefreshFailure(int statusCode) {
    // Treat auth rejections and malformed/unknown client failures as definitive.
    // 5xx is transient; keep refresh token so sync can retry later.
    return statusCode == 400 ||
        statusCode == 401 ||
        statusCode == 403 ||
        statusCode == 404 ||
        statusCode == 409 ||
        statusCode == 422;
  }

  void _clearSessionLocal() {
    _token = null;
    _refreshToken = null;
    _sessionId = null;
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
  ///
  /// Supports legacy `since` cursor and composite cursor (`sinceId` or opaque
  /// `cursor`) for deterministic same-timestamp pagination.
  Future<Map<String, dynamic>> pullSync({
    String? since,
    String? sinceId,
    String? cursor,
    int limit = 100,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      if (since != null && since.isNotEmpty) 'since': since,
      if (sinceId != null && sinceId.isNotEmpty) 'sinceId': sinceId,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    };
    final uri = _uri('/v1/sync/pull').replace(queryParameters: query);
    final res =
        await _sendWithRefresh((_) => _client.get(uri, headers: _headers()));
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

  /// Fetch the user's encrypted key bundle (ciphertext-only metadata).
  /// Returns null when no bundle exists (404).
  Future<Map<String, dynamic>?> getKeyBundle() async {
    final res = await _authorizedGet('/api/keys/bundle');
    if (res.statusCode == 404) return null;
    final data = _decode(res);
    _assertCiphertextOnly(data);
    return data;
  }

  /// Upsert the user's encrypted key bundle. Ciphertext-only; never send raw AMK/password.
  Future<Map<String, dynamic>> putKeyBundle(Map<String, dynamic> bundle) async {
    _assertCiphertextOnly(bundle);
    final res = await _authorizedPut('/api/keys/bundle', bundle);
    final data = _decode(res);
    _assertCiphertextOnly(data);
    return data;
  }

  /// The encrypted profile settings that changed after revision [after], or
  /// null when the backend is too old to keep them.
  Future<Map<String, dynamic>?> getSettings({int after = 0}) async {
    final res = await _authorizedGet('/api/settings?after=$after');
    if (res.statusCode == 404) return null;
    final data = _decode(res);
    _assertNoForbiddenInItems(data['items']);
    return data;
  }

  /// Stores one encrypted profile setting. Returns what the backend has now:
  /// when a newer one was there already, that one and `accepted` false.
  Future<({Map<String, dynamic> item, bool accepted})> putSetting(
    String name,
    Map<String, dynamic> sealed,
  ) async {
    _assertCiphertextOnly(sealed);
    final res = await _authorizedPut('/api/settings/$name', sealed);
    if (res.statusCode == 409) {
      return (
        item: jsonDecode(res.body) as Map<String, dynamic>,
        accepted: false,
      );
    }
    return (item: _decode(res), accepted: true);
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
      'password',
      'secretKey',
      'secret_key',
      'key',
      'amk',
      'amk_raw',
      'masterKey',
      'master_key',
      'dek',
      'dek_raw',
      'privateKey',
      'private_key',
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
      'password',
      'secretKey',
      'secret_key',
      'key',
      'amk',
      'amk_raw',
      'masterKey',
      'master_key',
      'dek',
      'dek_raw',
      'privateKey',
      'private_key',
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
      final msg = body['error'] ?? body['message'] ?? res.body;
      throw CottonApiException(res.statusCode, '$msg', body: body);
    }
    return body;
  }

  void dispose() => _client.close();
}
