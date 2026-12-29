import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Auth', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create();
    });

    tearDown(() {
      app.close();
    });

    Future<Map<String, dynamic>> register(
      String username,
      String password, {
      String? deviceId,
      String? deviceName,
    }) async {
      final res = await app.requestJson('POST', '/api/auth/register', body: {
        'username': username,
        'password': password,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceName != null) 'deviceName': deviceName,
      });
      return res;
    }

    Future<Map<String, dynamic>> login(
      String username,
      String password, {
      String? deviceId,
      String? deviceName,
    }) async {
      final res = await app.requestJson('POST', '/api/auth/login', body: {
        'username': username,
        'password': password,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceName != null) 'deviceName': deviceName,
      });
      return res;
    }

    test('the email has a field of its own', () async {
      const password = 'password123';
      Future<Map<String, dynamic>> send(String path, Map<String, Object?> id) =>
          app.requestJson('POST', '/api/auth/$path',
              body: {...id, 'password': password});
      Object? user(Map<String, dynamic> res) => (res['body'] as Map)['user'];

      final created = await send('register', {'email': ' Alice@Example.com '});
      expect(created['status'], 201);
      expect(user(created), containsPair('email', 'alice@example.com'));
      // Newer apps send both, for servers that only know the username.
      final both = await send('login',
          {'email': 'alice@example.com', 'username': 'alice@example.com'});
      expect(user(both), user(created));
      // Older apps send and read the username.
      final old = await send('login', {'username': 'alice@example.com'});
      expect(user(old), containsPair('username', 'alice@example.com'));

      expect((await send('register', {}))['status'], 400);
      expect((await send('login', {'email': 5}))['status'], 400);
    });

    test('an account from before email sign-in has no email', () async {
      app.db.createUser(AuthUserRecord(
        id: 'old',
        username: 'olduser',
        salt: 'x',
        passwordHash: hashPassword('password123'),
      ));
      final res = await login('olduser', 'password123');
      expect((res['body'] as Map)['user'],
          {'id': 'old', 'email': null, 'username': 'olduser'});
    });

    test('register issues access + refresh + session', () async {
      final res = await register('alice@example.com', 'password123',
          deviceId: 'dev-1', deviceName: 'Pixel');

      expect(res['status'], 201);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['tokenType'], 'Bearer');
      expect(body['expiresInSeconds'], 900);

      final user = body['user'] as Map<String, dynamic>;
      expect(user['id'], isA<String>());
      expect((user['id'] as String).isNotEmpty, isTrue);
      expect(user['username'], 'alice@example.com');

      final session = body['session'] as Map<String, dynamic>;
      expect(session['id'], isA<String>());
      expect((session['id'] as String).isNotEmpty, isTrue);
      expect(session['deviceId'], 'dev-1');
      expect(session['deviceName'], 'Pixel');

      expect(body['token'], isA<String>());
      expect(body['accessToken'], isA<String>());
      expect(body['refreshToken'], isA<String>());
      expect(body['accessToken'], equals(body['token']));
      expect(body['accessToken'], isNot(equals(body['refreshToken'])));

      // Access token works on protected endpoint.
      final sessions = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: body['accessToken'] as String);
      expect(sessions['status'], 200);
      final items = (sessions['body'] as Map<String, dynamic>)['items'] as List;
      expect(items, hasLength(1));
      final s0 = items.first as Map<String, dynamic>;
      expect(s0['id'], session['id']);
      expect(s0['isCurrent'], isTrue);
      expect(s0['isActive'], isTrue);
      expect(s0['deviceId'], 'dev-1');
      expect(s0['deviceName'], 'Pixel');

      // Refresh token works.
      final refreshed = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': body['refreshToken']});
      expect(refreshed['status'], 200);
      final rbody = refreshed['body'] as Map<String, dynamic>;
      expect(rbody['accessToken'], isA<String>());
      expect(rbody['refreshToken'], isA<String>());
    });

    test('login issues access + refresh + session', () async {
      final reg = await register('bob@example.com', 'password123');
      expect(reg['status'], 201);

      final res = await login('bob@example.com', 'password123',
          deviceId: 'dev-2', deviceName: 'iPhone');
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['tokenType'], 'Bearer');
      expect(body['expiresInSeconds'], 900);
      expect((body['user'] as Map<String, dynamic>)['username'], 'bob@example.com');
      expect((body['session'] as Map<String, dynamic>)['deviceId'], 'dev-2');
      expect(body['accessToken'], isA<String>());
      expect(body['refreshToken'], isA<String>());
      expect(body['accessToken'], equals(body['token']));

      // Access token works.
      final pull = await app.requestJson('GET', '/api/sync/pull',
          bearerToken: body['accessToken'] as String);
      expect(pull['status'], 200);
    });

    test('refresh rotates token (old revoked/replaced, new works)', () async {
      final reg = await register('carol@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final refresh1 = regBody['refreshToken'] as String;
      final sessionId = (regBody['session'] as Map<String, dynamic>)['id'];

      final refreshed = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh1});
      expect(refreshed['status'], 200);
      final body = refreshed['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['session']['id'], sessionId);

      final access2 = body['accessToken'] as String;
      final refresh2 = body['refreshToken'] as String;
      expect(access2, isNotEmpty);
      expect(refresh2, isNotEmpty);
      expect(refresh2, isNot(equals(refresh1)));
      expect(access2, isNot(equals(regBody['accessToken'])));

      // New access token works.
      final sessions = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: access2);
      expect(sessions['status'], 200);

      // Old refresh token is revoked/replaced in DB.
      final oldRec = app.db.refreshTokenByHash(hashToken(refresh1));
      expect(oldRec, isNotNull);
      expect(oldRec!.revokedAt, isNotNull);
      expect(oldRec.replacedBy, hashToken(refresh2));

      // New refresh token is active.
      final newRec = app.db.refreshTokenByHash(hashToken(refresh2));
      expect(newRec, isNotNull);
      expect(newRec!.revokedAt, isNull);
      expect(newRec.sessionId, sessionId);
    });

    test(
        'refresh replay of rotated token => 401 and revokes session (reuse detection)',
        () async {
      final reg = await register('dave@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final refresh1 = regBody['refreshToken'] as String;
      final sessionId =
          (regBody['session'] as Map<String, dynamic>)['id'] as String;

      // Legitimate rotation.
      final first = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh1});
      expect(first['status'], 200);
      final firstBody = first['body'] as Map<String, dynamic>;
      final access2 = firstBody['accessToken'] as String;
      final refresh2 = firstBody['refreshToken'] as String;

      // Replay rotated token.
      final replay = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh1});
      expect(replay['status'], 401);
      expect((replay['body'] as Map<String, dynamic>)['error'],
          'Invalid or expired refresh token');

      // Session is revoked => access token from rotated session no longer works.
      final sessions = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: access2);
      expect(sessions['status'], 401);

      // The legitimately issued refresh2 is also invalidated because the session
      // was revoked (reuse detection revokes the whole session).
      final refresh2Attempt = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh2});
      expect(refresh2Attempt['status'], 401);

      // DB confirms session revoked.
      final session = app.db
          .findSessionById(sessionId, userId: regBody['user']['id'] as String);
      expect(session, isNotNull);
      expect(session!.isRevoked, isTrue);
    });

    test('revoked and expired refresh tokens are rejected', () async {
      final reg = await register('erin@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final userId = (regBody['user'] as Map<String, dynamic>)['id'] as String;
      final sessionId =
          (regBody['session'] as Map<String, dynamic>)['id'] as String;

      // Expired refresh token.
      final expiredHash = hashToken('expired-refresh-token');
      app.db.createRefreshToken(
        tokenHash: expiredHash,
        userId: userId,
        sessionId: sessionId,
        ttl: const Duration(seconds: -1),
      );
      final expiredRes = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': 'expired-refresh-token'});
      expect(expiredRes['status'], 401);
      expect((expiredRes['body'] as Map<String, dynamic>)['error'],
          'Invalid or expired refresh token');

      // Revoked (but not replaced) refresh token.
      final revokedHash = hashToken('revoked-refresh-token');
      app.db.createRefreshToken(
        tokenHash: revokedHash,
        userId: userId,
        sessionId: sessionId,
        ttl: const Duration(days: 30),
      );
      app.db.revokeRefreshToken(revokedHash);
      final revokedRes = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': 'revoked-refresh-token'});
      expect(revokedRes['status'], 401);
      expect((revokedRes['body'] as Map<String, dynamic>)['error'],
          'Invalid or expired refresh token');
    });

    test('logout revokes current session and refresh token', () async {
      final reg = await register('frank@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final access = regBody['accessToken'] as String;
      final refresh = regBody['refreshToken'] as String;

      final logout = await app.requestJson(
        'POST',
        '/api/auth/logout',
        bearerToken: access,
        body: {'refreshToken': refresh},
      );
      expect(logout['status'], 200);
      expect((logout['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Access token invalidated.
      final after = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: access);
      expect(after['status'], 401);

      // Refresh token invalidated.
      final refreshRes = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh});
      expect(refreshRes['status'], 401);
    });

    test('revoke-current invalidates current access and refresh tokens',
        () async {
      final reg = await register('gina@example.com', 'password123');
      final body = reg['body'] as Map<String, dynamic>;
      final access = body['accessToken'] as String;
      final refresh = body['refreshToken'] as String;

      final res = await app.requestJson(
        'POST',
        '/api/auth/sessions/revoke-current',
        bearerToken: access,
      );
      expect(res['status'], 200);
      final resBody = res['body'] as Map<String, dynamic>;
      expect(resBody['ok'], isTrue);
      expect(resBody['revokedSessionId'],
          (body['session'] as Map<String, dynamic>)['id']);

      final after = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: access);
      expect(after['status'], 401);

      final refreshRes = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh});
      expect(refreshRes['status'], 401);
    });

    test('revoke-all invalidates all sessions/tokens for the user', () async {
      final reg = await register('harry@example.com', 'password123', deviceId: 'd1');
      final login2 = await login('harry@example.com', 'password123', deviceId: 'd2');
      expect(reg['status'], 201);
      expect(login2['status'], 200);

      final body1 = reg['body'] as Map<String, dynamic>;
      final body2 = login2['body'] as Map<String, dynamic>;
      final access1 = body1['accessToken'] as String;
      final access2 = body2['accessToken'] as String;
      final refresh1 = body1['refreshToken'] as String;
      final refresh2 = body2['refreshToken'] as String;

      // Revoke all using session 1.
      final res = await app.requestJson(
        'POST',
        '/api/auth/sessions/revoke-all',
        bearerToken: access1,
      );
      expect(res['status'], 200);
      expect((res['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Both access tokens invalid.
      expect(
        (await app.requestJson('GET', '/api/auth/sessions',
            bearerToken: access1))['status'],
        401,
      );
      expect(
        (await app.requestJson('GET', '/api/auth/sessions',
            bearerToken: access2))['status'],
        401,
      );

      // Both refresh tokens invalid.
      expect(
        (await app.requestJson('POST', '/api/auth/refresh',
            body: {'refreshToken': refresh1}))['status'],
        401,
      );
      expect(
        (await app.requestJson('POST', '/api/auth/refresh',
            body: {'refreshToken': refresh2}))['status'],
        401,
      );
    });

    test(
        'revoke-by-id enforces ownership and invalidates target session tokens',
        () async {
      // User A has two sessions.
      final a1 = await register('alice_a@example.com', 'password123', deviceId: 'a1');
      final a2 = await login('alice_a@example.com', 'password123', deviceId: 'a2');
      final a1Body = a1['body'] as Map<String, dynamic>;
      final a2Body = a2['body'] as Map<String, dynamic>;
      final a1Access = a1Body['accessToken'] as String;
      final a1Refresh = a1Body['refreshToken'] as String;
      final a2Access = a2Body['accessToken'] as String;
      final a2SessionId =
          (a2Body['session'] as Map<String, dynamic>)['id'] as String;

      // User B.
      final bReg = await register('bob_b@example.com', 'password123', deviceId: 'b1');
      final bBody = bReg['body'] as Map<String, dynamic>;
      final bAccess = bBody['accessToken'] as String;
      final bSessionId =
          (bBody['session'] as Map<String, dynamic>)['id'] as String;

      // A cannot revoke B's session.
      final cannot = await app.requestJson(
        'POST',
        '/api/auth/sessions/$bSessionId/revoke',
        bearerToken: a1Access,
      );
      expect(cannot['status'], 404);
      expect((cannot['body'] as Map<String, dynamic>)['error'], 'Not found');

      // B session still works.
      final bStillWorks = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: bAccess);
      expect(bStillWorks['status'], 200);

      // A can revoke own other session (a2) using a1.
      final revokeA2 = await app.requestJson(
        'POST',
        '/api/auth/sessions/$a2SessionId/revoke',
        bearerToken: a1Access,
      );
      expect(revokeA2['status'], 200);
      final revokeBody = revokeA2['body'] as Map<String, dynamic>;
      expect(revokeBody['ok'], isTrue);
      expect(revokeBody['revokedSessionId'], a2SessionId);

      // a2 tokens invalidated.
      expect(
        (await app.requestJson('GET', '/api/auth/sessions',
            bearerToken: a2Access))['status'],
        401,
      );
      expect(
        (await app.requestJson('POST', '/api/auth/refresh',
            body: {'refreshToken': a2Body['refreshToken']}))['status'],
        401,
      );

      // a1 still works.
      expect(
        (await app.requestJson('GET', '/api/auth/sessions',
            bearerToken: a1Access))['status'],
        200,
      );
      // a1 refresh still works? (not revoked) - sanity check by not consuming it; just confirm session active.
      final a1Rec = app.db.refreshTokenByHash(hashToken(a1Refresh));
      expect(a1Rec, isNotNull);
      expect(a1Rec!.revokedAt, isNull);
    });
  });
}
