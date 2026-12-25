import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('CottonApiClient', () {
    test('refresh is singleflight for concurrent 401 responses', () async {
      var refreshCalls = 0;
      var pullCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(request.method, 'POST');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'refresh-1');
          return http.Response(
            jsonEncode({
              'accessToken': 'new-access',
              'refreshToken': 'new-refresh',
              'session': {'id': 'sess-2'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/pull') {
          pullCalls++;
          final auth = request.headers['authorization'];
          if (auth == 'Bearer old-access') {
            return http.Response(
              jsonEncode({'error': 'unauthorized'}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          if (auth == 'Bearer new-access') {
            return http.Response(
              jsonEncode({
                'items': <Object>[],
                'nextSince': '2026-01-01T00:00:00Z',
                'hasMore': false,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('unexpected auth: $auth', 500);
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      api.setToken('old-access');
      api.setRefreshToken('refresh-1');
      api.setSessionId('sess-1');

      final results = await Future.wait([
        api.pullSync(),
        api.pullSync(),
      ]);

      expect(refreshCalls, 1, reason: 'concurrent 401s must share one refresh');
      expect(pullCalls, 4, reason: '2 initial 401s + 2 retries');
      expect(api.token, 'new-access');
      expect(api.refreshToken, 'new-refresh');
      expect(api.sessionId, 'sess-2');
      expect(results, hasLength(2));
    });

    test('refresh failure on auth rejection clears local session', () async {
      var refreshCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          return http.Response(
            jsonEncode({'error': 'invalid_refresh'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'error': 'unauthorized'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      api.setToken('old-access');
      api.setRefreshToken('refresh-1');
      api.setSessionId('sess-1');

      final ok = await api.refreshSession();

      expect(ok, isFalse);
      expect(refreshCalls, 1);
      expect(api.token, isNull);
      expect(api.refreshToken, isNull);
      expect(api.sessionId, isNull);
      expect(api.hasSession, isFalse);
    });

    test('pushSync rejects forbidden secret/plaintext fields', () async {
      final api = CottonApiClient(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: 'http://localhost:3000',
      );

      expect(
        () => api.pushSync([
          {
            'id': 'x',
            'secretKey': 'LEAK',
            'cipherText': [1, 2, 3],
          },
        ]),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('upsertEncryptBox rejects forbidden fields', () async {
      final api = CottonApiClient(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: 'http://localhost:3000',
      );

      expect(
        () => api.upsertEncryptBox({
          'id': 'x',
          'plaintext': 'hello',
          'cipherText': [1],
        }),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
