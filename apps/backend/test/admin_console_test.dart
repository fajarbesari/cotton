import 'dart:convert';

import 'package:cotton_backend/src/admin/admin_auth.dart';
import 'package:cotton_backend/src/admin/secret_cipher.dart';
import 'package:cotton_backend/src/auth.dart' show hashToken;
import 'package:cotton_backend/src/admin/totp.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Admin console MVP', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner', String password = 'owner-password-123'}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
      });
    }

    Future<Map<String, dynamic>> registerUser(String username, String password) {
      return app.requestJson('POST', '/api/auth/register', body: {
        'username': username,
        'password': password,
        'deviceId': 'dev-1',
        'deviceName': 'Pixel',
      });
    }

    Future<Map<String, dynamic>> loginUser(String username, String password) {
      return app.requestJson('POST', '/api/auth/login', body: {
        'username': username,
        'password': password,
      });
    }

    test('admin login succeeds and returns safe profile/token', () async {
      seedAdmin();

      final res = await adminLogin();
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['tokenType'], 'Bearer');
      expect(body['accessToken'], isA<String>());
      expect((body['accessToken'] as String).isNotEmpty, isTrue);

      final admin = body['admin'] as Map<String, dynamic>;
      expect(admin['id'], 'admin-1');
      expect(admin['username'], 'owner');
      expect(admin['role'], 'owner');
      expect(admin.containsKey('password_hash'), isFalse);
      expect(admin.containsKey('passwordHash'), isFalse);
      expect(admin.containsKey('mfa_totp_secret'), isFalse);
    });

    test('admin token does not work on end-user endpoints and vice versa',
        () async {
      seedAdmin();
      final adminRes = await adminLogin();
      final adminToken =
          (adminRes['body'] as Map<String, dynamic>)['accessToken'] as String;

      final userRes = await registerUser('alice@example.com', 'password123');
      final userToken = ((userRes['body'] as Map<String, dynamic>)['accessToken']
          as String);

      // Admin token on user endpoint -> unauthorized.
      final adminOnUser = await app.requestJson('GET', '/api/sync/pull',
          bearerToken: adminToken);
      expect(adminOnUser['status'], 401);

      // User token on admin endpoint -> unauthorized.
      final userOnAdmin = await app.requestJson('GET', '/admin/v1/me',
          bearerToken: userToken);
      expect(userOnAdmin['status'], 401);
    });

    test('RBAC denies support_readonly from audit/health admin metrics', () async {
      seedAdmin(
          id: 'support-1',
          username: 'support',
          password: 'support-password-123',
          role: 'support_readonly');

      final login = await adminLogin(
          username: 'support', password: 'support-password-123');
      expect(login['status'], 200);
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;

      final audit = await app.requestJson('GET', '/admin/v1/audit',
          bearerToken: token);
      expect(audit['status'], 403);
      expect((audit['body'] as Map<String, dynamic>)['code'], 'forbidden');

      final health = await app.requestJson('GET', '/admin/v1/health',
          bearerToken: token);
      expect(health['status'], 403);

      // But support can read users.
      await registerUser('bob@example.com', 'password123');
      final users = await app.requestJson('GET', '/admin/v1/users',
          bearerToken: token);
      expect(users['status'], 200);
    });

    test('disabled end user cannot login/refresh/sync', () async {
      seedAdmin();
      final adminLoginRes = await adminLogin();
      final adminToken =
          (adminLoginRes['body'] as Map<String, dynamic>)['accessToken']
              as String;

      final reg = await registerUser('carol@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final userId = (regBody['user'] as Map<String, dynamic>)['id'] as String;
      final userToken = regBody['accessToken'] as String;
      final refresh = regBody['refreshToken'] as String;

      // Disable user via admin endpoint.
      final disable = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/disable',
        bearerToken: adminToken,
        body: {'reason': 'support request'},
      );
      expect(disable['status'], 200);
      expect((disable['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Existing token blocked by auth middleware (defense in depth / revoked).
      final sync = await app.requestJson('GET', '/api/sync/pull',
          bearerToken: userToken);
      expect(sync['status'], anyOf(401, 403));
      final syncBody = sync['body'] as Map<String, dynamic>;
      // after disable we revoke sessions; requireAuth may return unauthorized (revoked) or account_disabled
      expect(syncBody['code'], anyOf('unauthorized', 'account_disabled'));

      // Login blocked.
      final login = await loginUser('carol@example.com', 'password123');
      expect(login['status'], 403);
      expect((login['body'] as Map<String, dynamic>)['code'], 'account_disabled');

      // Refresh blocked.
      final refreshRes = await app.requestJson('POST', '/api/auth/refresh',
          body: {'refreshToken': refresh});
      expect(refreshRes['status'], 403);
      expect(
          (refreshRes['body'] as Map<String, dynamic>)['code'], 'account_disabled');

      // Re-enable allows login again.
      final enable = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/enable',
        bearerToken: adminToken,
        body: {'reason': 'resolved'},
      );
      expect(enable['status'], 200);
      final login2 = await loginUser('carol@example.com', 'password123');
      expect(login2['status'], 200);
    });

    test('disable revokes sessions and revoke-sessions works', () async {
      seedAdmin();
      final adminToken =
          ((await adminLogin())['body'] as Map<String, dynamic>)['accessToken']
              as String;

      final reg = await registerUser('dave@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final userId = (regBody['user'] as Map<String, dynamic>)['id'] as String;
      final access1 = regBody['accessToken'] as String;
      final refresh1 = regBody['refreshToken'] as String;

      // Second session
      final login2 = await loginUser('dave@example.com', 'password123');
      final login2Body = login2['body'] as Map<String, dynamic>;
      final access2 = login2Body['accessToken'] as String;

      final revoke = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/revoke-sessions',
        bearerToken: adminToken,
        body: {'reason': 'suspicious activity'},
      );
      expect(revoke['status'], 200);
      expect((revoke['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Both sessions invalid.
      expect(
          (await app.requestJson('GET', '/api/sync/pull',
              bearerToken: access1))['status'],
          401);
      expect(
          (await app.requestJson('GET', '/api/sync/pull',
              bearerToken: access2))['status'],
          401);
      expect(
          (await app.requestJson('POST', '/api/auth/refresh',
              body: {'refreshToken': refresh1}))['status'],
          401);

      // User can login again (not disabled, just sessions revoked).
      final login3 = await loginUser('dave@example.com', 'password123');
      expect(login3['status'], 200);
    });

    test('admin endpoints return safe metadata only (no secret/ciphertext fields)',
        () async {
      seedAdmin();
      final adminToken =
          ((await adminLogin())['body'] as Map<String, dynamic>)['accessToken']
              as String;

      final reg = await registerUser('eve@example.com', 'password123');
      final regBody = reg['body'] as Map<String, dynamic>;
      final userId = (regBody['user'] as Map<String, dynamic>)['id'] as String;
      final userToken = regBody['accessToken'] as String;

      // Create encryptbox + key bundle for the user (contains ciphertext/key envelope).
      await app.requestJson('POST', '/api/encryptboxes', bearerToken: userToken, body: {
        'id': 'box-1',
        'algorithm': 'xchacha20poly1305',
        'cipherText': [1, 2, 3],
        'nonce': [4, 5, 6],
        'mac': [7, 8, 9],
        'updatedAt': '2026-01-01T00:00:00.000Z',
        'keyVersion': 1,
        'dekWrapAlg': 'aes-256-gcm',
        'dekWrapNonce': 'wrapnonce',
        'dekWrapCipherText': 'wrapcipher',
        'dekWrapMac': 'wrapmac',
      });
      await app.requestJson('PUT', '/api/keys/bundle', bearerToken: userToken, body: {
        'version': 1,
        'kdf_name': 'argon2id',
        'kdf_salt': 'salt',
        'kdf_params': {'m': 1024, 't': 1, 'p': 1},
        'wrap_alg': 'aes-256-gcm',
        'amk_nonce': 'nonce',
        'amk_cipher_text': 'cipher',
        'amk_mac': 'mac',
      });

      final list = await app.requestJson('GET', '/admin/v1/users?query=eve',
          bearerToken: adminToken);
      expect(list['status'], 200);
      final detail = await app.requestJson('GET', '/admin/v1/users/$userId',
          bearerToken: adminToken);
      expect(detail['status'], 200);

      final audit = await app.requestJson('GET', '/admin/v1/audit',
          bearerToken: ((await adminLogin())['body']
              as Map<String, dynamic>)['accessToken'] as String);
      expect(audit['status'], 200);

      final health = await app.requestJson('GET', '/admin/v1/health',
          bearerToken: ((await adminLogin())['body']
              as Map<String, dynamic>)['accessToken'] as String);
      expect(health['status'], 200);

      final combinedJson = jsonEncode({
        'list': list['body'],
        'detail': detail['body'],
        'audit': audit['body'],
        'health': health['body'],
      });

      const forbidden = [
        'cipherText',
        'cipher_text',
        'amk_cipher_text',
        'amk_nonce',
        'amk_mac',
        'kdf_salt',
        'kdf_params',
        'dekWrapCipherText',
        'dekWrapNonce',
        'dekWrapMac',
        'dek_wrap_cipher_text',
        'dek_wrap_nonce',
        'dek_wrap_mac',
        'password_hash',
        'passwordHash',
        'salt',
        'token_hash',
        'tokenHash',
        'accessToken',
        'refreshToken',
        'secretKey',
        'plaintext',
        'pin',
      ];

      for (final key in forbidden) {
        expect(combinedJson.contains('"$key"'), isFalse,
            reason: 'admin response leaked forbidden field: $key');
      }

      // Sanity: metadata is present.
      final detailBody = detail['body'] as Map<String, dynamic>;
      final user = detailBody['user'] as Map<String, dynamic>;
      expect(user['id'], userId);
      expect(user['username'], 'eve@example.com');
      expect(user['hasKeyBundle'], isTrue);
      expect(user['keyBundleVersion'], 1);
      expect(user['encryptboxCount'], 1);
      expect(user['deletedEncryptboxCount'], 0);

      final sessions = detailBody['sessions'] as List;
      expect(sessions, isNotEmpty);
      final sessionJson = jsonEncode(sessions);
      expect(sessionJson.contains('token'), isFalse);
      expect(sessionJson.contains('hash'), isFalse);
    });

    test('admin mutation writes audit records and requires reason', () async {
      seedAdmin();
      final adminToken =
          ((await adminLogin())['body'] as Map<String, dynamic>)['accessToken']
              as String;

      final reg = await registerUser('frank@example.com', 'password123');
      final userId =
          ((reg['body'] as Map<String, dynamic>)['user']
              as Map<String, dynamic>)['id'] as String;

      // Missing reason rejected.
      final missingReason = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/disable',
        bearerToken: adminToken,
        body: {},
      );
      expect(missingReason['status'], 400);

      final disable = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/disable',
        bearerToken: adminToken,
        body: {'reason': 'abuse'},
      );
      expect(disable['status'], 200);

      final audit = await app.requestJson('GET', '/admin/v1/audit',
          bearerToken: adminToken);
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.any((e) => e['action'] == 'admin.login.success'), isTrue);
      expect(
          items.any((e) =>
              e['action'] == 'admin.user.disable' &&
              e['targetId'] == userId &&
              e['outcome'] == 'success' &&
              e['reason'] == 'abuse'),
          isTrue);
    });
  });

  group('Admin MFA TOTP', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner',
        String password = 'owner-password-123',
        String? otp}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });
    }

    test('enroll returns one-time secret and does not enable MFA yet', () async {
      seedAdmin();
      final login = await adminLogin();
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      final body = enroll['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['issuer'], 'Cotton Admin');
      expect(body['account'], 'owner');
      expect(body['secret_base32'], isA<String>());
      expect((body['secret_base32'] as String).isNotEmpty, isTrue);
      expect(body['otpauth_uri'], isA<String>());
      final uri = body['otpauth_uri'] as String;
      expect(uri, contains('otpauth://totp/'));
      expect(uri, contains('secret='));
      expect(uri, contains('issuer=Cotton+Admin'));

      // Not enabled yet.
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      expect(me['status'], 200);
      final admin = (me['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>;
      expect(admin['mfa_enabled'], isFalse);
      // Secrets must not appear in profile.
      expect(jsonEncode(me['body']).contains('mfa_secret'), isFalse);
      expect(jsonEncode(me['body']).contains('mfa_pending_secret'), isFalse);
      expect(jsonEncode(me['body']).contains('secret_base32'), isFalse);
      expect(jsonEncode(me['body']).contains('otpauth_uri'), isFalse);

      // Password-only login still works before confirm.
      final login2 = await adminLogin();
      expect(login2['status'], 200);
      expect((login2['body'] as Map<String, dynamic>)['mfa_required'], isFalse);
    });

    test('confirm enables MFA and login then requires valid otp', () async {
      seedAdmin();
      final login = await adminLogin();
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final code = Totp.codeAt(secret);

      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': code},
      );
      expect(confirm['status'], 200);
      final confirmBody = confirm['body'] as Map<String, dynamic>;
      expect(confirmBody['ok'], isTrue);
      final confirmedAdmin =
          confirmBody['admin'] as Map<String, dynamic>;
      expect(confirmedAdmin['mfa_enabled'], isTrue);
      // No secrets in confirm response.
      final confirmJson = jsonEncode(confirmBody);
      expect(confirmJson.contains('mfa_secret'), isFalse);
      expect(confirmJson.contains('mfa_pending_secret'), isFalse);
      expect(confirmJson.contains('secret_base32'), isFalse);

      // Login without otp rejected when enabled.
      final noOtp = await adminLogin();
      expect(noOtp['status'], 401);
      expect((noOtp['body'] as Map<String, dynamic>)['code'], 'mfa_code_required');

      // Wrong otp rejected.
      final wrongOtp = await adminLogin(otp: '000000');
      expect(wrongOtp['status'], 401);
      expect((wrongOtp['body'] as Map<String, dynamic>)['code'], 'invalid_credentials');

      // Correct otp accepted. Confirm already consumed the current TOTP step
      // (replay guard), so use a one-time recovery code for this login.
      final recoveryCodes =
          (confirmBody['recovery_codes'] as List).cast<String>();
      final ok = await adminLogin(otp: recoveryCodes.first);
      expect(ok['status'], 200);
      final okBody = ok['body'] as Map<String, dynamic>;
      expect(okBody['mfa_required'], isTrue);
      expect((okBody['admin'] as Map<String, dynamic>)['mfa_enabled'], isTrue);
      expect(okBody['accessToken'], isA<String>());
    });

    test('confirm rejects invalid code and keeps MFA disabled', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);

      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': '123456'},
      );
      expect(confirm['status'], 400);
      expect((confirm['body'] as Map<String, dynamic>)['code'], 'invalid_code');

      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      final admin = (me['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>;
      expect(admin['mfa_enabled'], isFalse);
    });

    test('disable requires code and reason and then allows password-only login', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: token, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);
      final recoveryCodes =
          ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
              .cast<String>();

      // Missing reason.
      final noReason = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(noReason['status'], 400);

      // Missing code.
      final noCode = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'reason': 'lost device'},
      );
      expect(noCode['status'], 400);

      // Wrong code.
      final wrong = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'code': '000000', 'reason': 'lost device'},
      );
      expect(wrong['status'], 400);
      expect((wrong['body'] as Map<String, dynamic>)['code'], 'invalid_code');

      // Correct code + reason disables. Use a recovery code because confirm
      // already consumed the current TOTP step (replay guard).
      final ok = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'code': recoveryCodes.first, 'reason': 'lost device'},
      );
      expect(ok['status'], 200);
      final okBody = ok['body'] as Map<String, dynamic>;
      expect(okBody['ok'], isTrue);
      expect((okBody['admin'] as Map<String, dynamic>)['mfa_enabled'], isFalse);

      // Login works without otp again.
      final login2 = await adminLogin();
      expect(login2['status'], 200);
      expect((login2['body'] as Map<String, dynamic>)['mfa_required'], isFalse);
    });

    test('admin responses never leak MFA secrets except enroll response', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      final enrollBody = enroll['body'] as Map<String, dynamic>;
      final secret = enrollBody['secret_base32'] as String;

      // Enroll response is allowed to contain secret (one-time).
      expect(enrollBody.containsKey('secret_base32'), isTrue);
      expect(enrollBody.containsKey('otpauth_uri'), isTrue);

      await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: token, body: {'code': Totp.codeAt(secret)});

      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      final login = await adminLogin(otp: Totp.codeAt(secret));
      final users = await app.requestJson('GET', '/admin/v1/users', bearerToken: token);
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: token);

      final combined = jsonEncode({
        'me': me['body'],
        'login': login['body'],
        'users': users['body'],
        'audit': audit['body'],
      });

      const forbidden = [
        'mfa_secret',
        'mfa_pending_secret',
        'mfaSecret',
        'mfaPendingSecret',
        'secret_base32',
        'secretBase32',
        'otpauth_uri',
        'otpauthUri',
      ];
      for (final key in forbidden) {
        expect(combined.contains('"$key"'), isFalse,
            reason: 'leaked forbidden MFA field: $key');
      }
      // The raw secret value should not appear anywhere in non-enroll responses.
      expect(combined.contains(secret), isFalse,
          reason: 'raw TOTP secret leaked in non-enroll response');
    });
  });

  group('Admin MFA hardening', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner',
        String password = 'owner-password-123',
        String? otp}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });
    }


    test('issuer comes from config', () async {
      app.close();
      app = TestApp.create(adminConsoleEnabled: true, adminMfaIssuer: 'Cotton Test Issuer');
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      final body = enroll['body'] as Map<String, dynamic>;
      expect(body['issuer'], 'Cotton Test Issuer');
      final uri = body['otpauth_uri'] as String;
      expect(uri, contains('issuer=Cotton+Test+Issuer'));
    });

    test('confirm returns recovery codes once and stores only hashes', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);
      final body = confirm['body'] as Map<String, dynamic>;
      final codes = (body['recovery_codes'] as List).cast<String>();
      expect(codes.length, 8);
      expect(codes.toSet().length, 8);
      // Codes are human-readable and not the TOTP secret.
      expect(codes.every((c) => c.contains('-')), isTrue);
      expect(codes.any((c) => c == secret), isFalse);

      // No plaintext codes stored in DB; only hashes.
      final rows = app.db.db.select(
          'SELECT code_hash, used_at FROM admin_mfa_recovery_codes WHERE admin_user_id = ?',
          ['admin-1']);
      expect(rows.length, 8);
      for (final row in rows) {
        final hash = row['code_hash'] as String;
        expect(hash.length, 64); // sha256 hex
        expect(row['used_at'], isNull);
        // Ensure no plaintext code is stored.
        for (final code in codes) {
          expect(hash == code, isFalse);
        }
      }

      // Confirm response is the only place codes appear; me/login/audit don't leak them.
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: token);
      final combined = jsonEncode({'me': me['body'], 'audit': audit['body']});
      for (final code in codes) {
        expect(combined.contains(code), isFalse, reason: 'recovery code leaked');
      }
    });

    test('recovery code can be used once for login when MFA enabled', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token, body: {'code': Totp.codeAt(secret)});
      final codes = ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
          .cast<String>();

      // Use first recovery code for login.
      final login1 = await adminLogin(otp: codes.first);
      expect(login1['status'], 200);
      expect((login1['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Same recovery code cannot be reused.
      final login2 = await adminLogin(otp: codes.first);
      expect(login2['status'], 401);

      // Another unused recovery code still works.
      final login3 = await adminLogin(otp: codes[1]);
      expect(login3['status'], 200);
    });

    test('TOTP replay guard accepts only newer steps', () async {
      seedAdmin();
      final fixed = DateTime.utc(2026, 1, 1, 0, 0, 0);
      final step = Totp.stepAt(time: fixed);
      expect(app.db.tryMarkAdminTotpStepUsed('admin-1', step), isTrue);
      // Same step rejected (replay).
      expect(app.db.tryMarkAdminTotpStepUsed('admin-1', step), isFalse);
      // Older step rejected.
      expect(app.db.tryMarkAdminTotpStepUsed('admin-1', step - 1), isFalse);
      // Newer step accepted.
      expect(app.db.tryMarkAdminTotpStepUsed('admin-1', step + 1), isTrue);
    });

    test('TOTP replay is rejected at login endpoint (same step reused)', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirmCode = Totp.codeAt(secret);
      await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: token, body: {'code': confirmCode});

      // Confirm consumed the current step; replaying the same step must fail.
      final usedStep = app.db.findAdminUserById('admin-1')!.mfaLastUsedStep!;
      final replayTime =
          DateTime.fromMillisecondsSinceEpoch(usedStep * 30 * 1000, isUtc: true);
      final replayCode = Totp.codeAt(secret, time: replayTime);
      final replay = await adminLogin(otp: replayCode);
      expect(replay['status'], 401,
          reason: 'same TOTP step must not be accepted twice');
    });

    test('MFA disable rejects replayed TOTP step with machine-detectable code', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirmCode = Totp.codeAt(secret);
      final confirm = await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: token, body: {'code': confirmCode});
      expect(confirm['status'], 200);

      // Same TOTP window step was consumed by confirm; disable must reject it
      // as a replay (not as a generic invalid code) so UI can guide the user.
      final usedStep = app.db.findAdminUserById('admin-1')!.mfaLastUsedStep!;
      final replayTime =
          DateTime.fromMillisecondsSinceEpoch(usedStep * 30 * 1000, isUtc: true);
      final replayCode = Totp.codeAt(secret, time: replayTime);
      final replay = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'code': replayCode, 'reason': 'replay check'},
      );
      expect(replay['status'], 400);
      final body = replay['body'] as Map<String, dynamic>;
      expect(body['code'], 'mfa_code_replayed');
      expect(body['error'], contains('Wait for the next code'));

      // MFA must still be enabled (replay was rejected, not accepted).
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      expect((me['body'] as Map<String, dynamic>)['admin']['mfa_enabled'], isTrue);
    });

    test('confirm revokes other admin sessions but keeps current', () async {
      seedAdmin();
      final login1 = await adminLogin();
      final token1 =
          (login1['body'] as Map<String, dynamic>)['accessToken'] as String;
      final login2 = await adminLogin();
      final token2 =
          (login2['body'] as Map<String, dynamic>)['accessToken'] as String;

      // Enroll + confirm using token1.
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token1);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token1, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);

      // Current session (token1) still works.
      final me1 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token1);
      expect(me1['status'], 200);

      // Other session (token2) was revoked.
      final me2 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token2);
      expect(me2['status'], 401);
    });

    test('disable revokes other admin sessions but keeps current', () async {
      seedAdmin();
      final login1 = await adminLogin();
      final token1 =
          (login1['body'] as Map<String, dynamic>)['accessToken'] as String;

      // Enable MFA.
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token1);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token1, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);
      final recoveryCodes =
          ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
              .cast<String>();

      // Create another active session directly for determinism.
      const token2 = 'other-token-plain';
      app.db.createAdminSession(
        sessionId: 'other-session',
        tokenHash: hashToken(token2),
        adminUserId: 'admin-1',
        ttl: const Duration(minutes: 15),
      );

      // Disable MFA using a recovery code (deterministic, avoids TOTP step timing).
      final disable = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/disable',
        bearerToken: token1,
        body: {'code': recoveryCodes.first, 'reason': 'rotating'},
      );
      expect(disable['status'], 200);

      // Current session still works.
      final me1 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token1);
      expect(me1['status'], 200);

      // Other session revoked.
      final me2 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token2);
      expect(me2['status'], 401);
    });

    test('MFA required blocks non-MFA admins from admin endpoints except allowlist', () async {
      app.close();
      app = TestApp.create(adminConsoleEnabled: true, adminMfaRequired: true);
      seedAdmin();

      final login = await adminLogin();
      expect(login['status'], 200);
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;

      // Allowed: me
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      expect(me['status'], 200);
      expect(((me['body'] as Map<String, dynamic>)['admin']
          as Map<String, dynamic>)['mfa_enabled'], isFalse);

      // Allowed: enroll
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      expect(enroll['status'], 200);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);

      // Blocked: users list (not in allowlist)
      final users = await app.requestJson('GET', '/admin/v1/users', bearerToken: token);
      expect(users['status'], 403);
      expect((users['body'] as Map<String, dynamic>)['code'], 'mfa_required');

      // Blocked: audit
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: token);
      expect(audit['status'], 403);
      expect((audit['body'] as Map<String, dynamic>)['code'], 'mfa_required');

      // Blocked: health
      final health = await app.requestJson('GET', '/admin/v1/health', bearerToken: token);
      expect(health['status'], 403);
      expect((health['body'] as Map<String, dynamic>)['code'], 'mfa_required');

      // Allowed: confirm (completes MFA bootstrap)
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);

      // After MFA enabled, endpoints are accessible.
      final users2 = await app.requestJson('GET', '/admin/v1/users', bearerToken: token);
      expect(users2['status'], 200);
    });

    test('recovery code login does not leak secrets and code is single-use', () async {
      seedAdmin();
      final token = ((await adminLogin())['body']
          as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token, body: {'code': Totp.codeAt(secret)});
      final codes = ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
          .cast<String>();
      final recovery = codes.first;

      final loginRes = await adminLogin(otp: recovery);
      expect(loginRes['status'], 200);
      final bodyJson = jsonEncode(loginRes['body']);
      expect(bodyJson.contains(recovery), isFalse);
      expect(bodyJson.contains('recovery_codes'), isFalse);
      expect(bodyJson.contains('secret_base32'), isFalse);

      // Code consumed.
      final again = await adminLogin(otp: recovery);
      expect(again['status'], 401);
    });
  });

  group('Admin MFA recovery codes + policy gaps', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner',
        String password = 'owner-password-123',
        String? otp}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });
    }

    Future<String> loginToken({String otp = ''}) async {
      final res = await adminLogin(otp: otp.isEmpty ? null : otp);
      expect(res['status'], 200);
      return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
    }

    Future<({String token, String secret, List<String> recoveryCodes})>
        enrollAndConfirm({String adminId = 'admin-1'}) async {
      final token = await loginToken();
      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(confirm['status'], 200);
      final codes = ((confirm['body'] as Map<String, dynamic>)['recovery_codes']
              as List)
          .cast<String>();
      return (token: token, secret: secret, recoveryCodes: codes);
    }

    test('GET recovery-codes returns remaining count only', () async {
      seedAdmin();
      final setup = await enrollAndConfirm();

      final res = await app.requestJson(
        'GET',
        '/admin/v1/auth/mfa/recovery-codes',
        bearerToken: setup.token,
      );
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect(body['remaining'], 8);
      expect(body['required'], isFalse);
      // Must not expose codes or hashes.
      expect(body.containsKey('recovery_codes'), isFalse);
      expect(body.containsKey('codes'), isFalse);
      final raw = jsonEncode(body);
      expect(raw.contains('code_hash'), isFalse);
      for (final code in setup.recoveryCodes) {
        expect(raw.contains(code), isFalse);
      }
    });

    test('GET recovery-codes rejects when MFA not enabled', () async {
      seedAdmin();
      final token = await loginToken();
      final res = await app.requestJson(
        'GET',
        '/admin/v1/auth/mfa/recovery-codes',
        bearerToken: token,
      );
      expect(res['status'], 400);
    });

    test('regenerate requires reason and code, rotates codes, revokes other sessions, audits', () async {
      seedAdmin();
      // Two sessions before confirm.
      final login1 = await adminLogin();
      final token1 =
          (login1['body'] as Map<String, dynamic>)['accessToken'] as String;
      final login2 = await adminLogin();
      final token2 =
          (login2['body'] as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
          'POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token1);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token1,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(confirm['status'], 200);
      final oldCodes = ((confirm['body'] as Map<String, dynamic>)['recovery_codes']
              as List)
          .cast<String>();

      // token2 was revoked by confirm.
      final me2 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token2);
      expect(me2['status'], 401);

      // Create a fresh extra session to verify regenerate revokes it.
      final login3 = await adminLogin(otp: oldCodes.first);
      expect(login3['status'], 200);
      final token3 =
          (login3['body'] as Map<String, dynamic>)['accessToken'] as String;

      // Missing reason.
      final missingReason = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: token1,
        body: {'code': oldCodes[1]},
      );
      expect(missingReason['status'], 400);

      // Missing code.
      final missingCode = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: token1,
        body: {'reason': 'rotate'},
      );
      expect(missingCode['status'], 400);

      // Wrong code.
      final wrong = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: token1,
        body: {'code': '000000', 'reason': 'rotate'},
      );
      expect(wrong['status'], 400);
      expect((wrong['body'] as Map<String, dynamic>)['code'], 'invalid_code');

      // Success with a valid recovery code.
      final regen = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: token1,
        body: {'code': oldCodes[1], 'reason': 'lost sheet'},
      );
      expect(regen['status'], 200);
      final regenBody = regen['body'] as Map<String, dynamic>;
      expect(regenBody['ok'], isTrue);
      final newCodes = (regenBody['recovery_codes'] as List).cast<String>();
      expect(newCodes.length, 8);
      expect(newCodes.toSet().length, 8);
      // New codes differ from old.
      expect(newCodes.toSet().intersection(oldCodes.toSet()), isEmpty);
      expect(regenBody['revoke_all_sessions'], isFalse);
      expect((regenBody['sessions_note'] as String).contains('This session remains active'),
          isTrue);

      // Current session still works.
      final me1 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token1);
      expect(me1['status'], 200);

      // Other session revoked.
      final me3 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token3);
      expect(me3['status'], 401);

      // Old unused code no longer works.
      final oldLogin = await adminLogin(otp: oldCodes[2]);
      expect(oldLogin['status'], 401);

      // New code works.
      final newLogin = await adminLogin(otp: newCodes.first);
      expect(newLogin['status'], 200);

      // Remaining count reflects consumed new code.
      final remaining = await app.requestJson(
        'GET',
        '/admin/v1/auth/mfa/recovery-codes',
        bearerToken: token1,
      );
      expect(remaining['status'], 200);
      expect((remaining['body'] as Map<String, dynamic>)['remaining'], 7);

      // Audit recorded.
      final audit = await app.requestJson('GET', '/admin/v1/audit',
          bearerToken: token1);
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      final regenAudit = items.firstWhere(
        (e) =>
            e['action'] == 'admin.mfa.recovery_codes.regenerate' &&
            e['outcome'] == 'success',
      );
      expect(regenAudit['reason'], 'lost sheet');
      expect(regenAudit['targetId'], 'admin-1');
      final meta = jsonDecode(regenAudit['metadataJson'] as String) as Map<String, dynamic>;
      expect(meta['recovery_codes_generated'], 8);
      expect(meta['revoke_all_sessions'], isFalse);
      // No codes leaked in audit metadata.
      expect(regenAudit['metadataJson'].toString().contains(newCodes.first), isFalse);
    });

    test('regenerate with revoke_all_sessions=true revokes current session too', () async {
      seedAdmin();
      final setup = await enrollAndConfirm();

      final regen = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: setup.token,
        body: {
          'code': setup.recoveryCodes.first,
          'reason': 'compromised',
          'revoke_all_sessions': true,
        },
      );
      expect(regen['status'], 200);
      final body = regen['body'] as Map<String, dynamic>;
      expect(body['revoke_all_sessions'], isTrue);
      expect((body['sessions_note'] as String).contains('Sign in again'), isTrue);
      expect((body['recovery_codes'] as List).length, 8);

      // Current session is revoked.
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: setup.token);
      expect(me['status'], 401);
    });

    test('confirm supports revoke_all_sessions=true', () async {
      seedAdmin();
      final login1 = await adminLogin();
      final token1 =
          (login1['body'] as Map<String, dynamic>)['accessToken'] as String;
      final login2 = await adminLogin();
      final token2 =
          (login2['body'] as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
          'POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token1);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token1,
        body: {'code': Totp.codeAt(secret), 'revoke_all_sessions': true},
      );
      expect(confirm['status'], 200);
      final body = confirm['body'] as Map<String, dynamic>;
      expect(body['revoke_all_sessions'], isTrue);
      expect((body['sessions_note'] as String).contains('Sign in again'), isTrue);

      // Both sessions revoked.
      final me1 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token1);
      expect(me1['status'], 401);
      final me2 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token2);
      expect(me2['status'], 401);
    });

    test('disable supports revoke_all_sessions=true', () async {
      seedAdmin();
      final setup = await enrollAndConfirm();
      // Extra session.
      final login2 = await adminLogin(otp: setup.recoveryCodes.first);
      final token2 =
          (login2['body'] as Map<String, dynamic>)['accessToken'] as String;

      final disable = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: setup.token,
        body: {
          'code': setup.recoveryCodes[1],
          'reason': 'cleanup',
          'revoke_all_sessions': true,
        },
      );
      expect(disable['status'], 200);
      final body = disable['body'] as Map<String, dynamic>;
      expect(body['revoke_all_sessions'], isTrue);
      expect((body['sessions_note'] as String).contains('Sign in again'), isTrue);

      final me1 = await app.requestJson('GET', '/admin/v1/me', bearerToken: setup.token);
      expect(me1['status'], 401);
      final me2 = await app.requestJson('GET', '/admin/v1/me', bearerToken: token2);
      expect(me2['status'], 401);
    });

    test('disable is rejected by policy when ADMIN_MFA_REQUIRED is true', () async {
      app.close();
      app = TestApp.create(adminConsoleEnabled: true, adminMfaRequired: true);
      seedAdmin();

      // Bootstrap MFA (allowed by policy).
      final token = await loginToken();
      final enroll = await app.requestJson(
          'POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(confirm['status'], 200);
      final recoveryCodes =
          ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
              .cast<String>();

      // The console asks this before it offers to turn it off.
      final status = await app.requestJson(
          'GET', '/admin/v1/auth/mfa/recovery-codes',
          bearerToken: token);
      expect((status['body'] as Map)['required'], isTrue);

      final disable = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token,
        body: {'code': recoveryCodes.first, 'reason': 'nope'},
      );
      expect(disable['status'], 403);
      final body = disable['body'] as Map<String, dynamic>;
      expect(body['code'], 'mfa_required_by_policy');
      expect((body['error'] as String).toLowerCase().contains('required'), isTrue);

      // MFA still enabled.
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: token);
      expect(me['status'], 200);
      final admin = (me['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>;
      expect(admin['mfa_enabled'], isTrue);

      // Audit recorded the denial.
      // Need an admin with audit permission to read audit; owner can.
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: token);
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      final denied = items.firstWhere(
        (e) => e['action'] == 'admin.mfa.disable' && e['outcome'] == 'denied',
      );
      expect(denied['reason'], 'nope');
      final meta = jsonDecode(denied['metadataJson'] as String) as Map<String, dynamic>;
      expect(meta['reason'], 'mfa_required_by_policy');
    });

    test('MFA endpoints are rate limited by dedicated admin_mfa bucket', () async {
      app.close();
      app = TestApp.create(
        adminConsoleEnabled: true,
        rateLimiter: RateLimiter(
          defaultPolicy:
              const RateBucketPolicy(maxRequests: 100, window: Duration(minutes: 1)),
          adminAuthPolicy:
              const RateBucketPolicy(maxRequests: 100, window: Duration(minutes: 1)),
          adminMfaPolicy:
              const RateBucketPolicy(maxRequests: 2, window: Duration(minutes: 1)),
          adminPolicy:
              const RateBucketPolicy(maxRequests: 100, window: Duration(minutes: 1)),
        ),
      );
      seedAdmin();
      // Login uses admin_auth bucket (limit 100) so it's not blocked.
      final token = await loginToken();

      // Enroll is under /auth/mfa/* so it uses admin_mfa bucket.
      final r1 = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      expect(r1['status'], 200);
      final r2 = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      expect(r2['status'], 200);
      // Third should be rate limited.
      final r3 = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll',
          bearerToken: token);
      expect(r3['status'], 429);
      expect((r3['body'] as Map<String, dynamic>)['code'], 'rate_limited');
    });
  });
  group('Admin MFA secret encryption at rest', () {
    late TestApp app;
    // 32-byte deterministic test key (base64).
    const testKeyB64 = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';

    setUp(() {
      app = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaEncryptionKey: testKeyB64,
      );
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner',
        String password = 'owner-password-123',
        String? otp}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });
    }

    test('stores MFA secret encrypted (not plain base32) and round-trip verify works',
        () async {
      seedAdmin();
      final login = await adminLogin();
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;

      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);

      // Pending secret in DB must be encrypted, not the plain base32.
      final pendingRow = app.db.db
          .select('SELECT mfa_pending_secret FROM admin_users WHERE id = ?', ['admin-1'])
          .first;
      final storedPending = pendingRow['mfa_pending_secret'] as String;
      expect(storedPending.startsWith('v1:'), isTrue);
      expect(storedPending.contains(secret), isFalse);

      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(confirm['status'], 200);

      // Active secret in DB must also be encrypted.
      final row = app.db.db
          .select('SELECT mfa_secret, mfa_pending_secret FROM admin_users WHERE id = ?',
              ['admin-1'])
          .first;
      final storedSecret = row['mfa_secret'] as String;
      expect(storedSecret.startsWith('v1:'), isTrue);
      expect(storedSecret.contains(secret), isFalse);
      expect(row['mfa_pending_secret'], isNull);

      // Round-trip: login with a valid recovery code works (decrypts transparently).
      final codes =
          ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List)
              .cast<String>();
      final login2 = await adminLogin(otp: codes.first);
      expect(login2['status'], 200);
      expect((login2['body'] as Map<String, dynamic>)['mfa_required'], isTrue);
    });

    test('legacy plain base32 secret still verifies (backward compat)', () async {
      seedAdmin();
      // Insert a legacy plain-text base32 secret directly.
      const legacySecret = 'JBSWY3DPEHPK3PXP';
      final now = DateTime.now().toUtc().toIso8601String();
      app.db.db.execute(
        '''UPDATE admin_users
           SET mfa_secret = ?, mfa_enabled_at = ?, mfa_pending_secret = NULL
           WHERE id = ?''',
        [legacySecret, now, 'admin-1'],
      );

      final ok = await adminLogin(otp: Totp.codeAt(legacySecret));
      expect(ok['status'], 200);
      expect((ok['body'] as Map<String, dynamic>)['mfa_required'], isTrue);

      final bad = await adminLogin(otp: '000000');
      expect(bad['status'], 401);
    });

    test('wrong or missing key fails safely for encrypted secrets', () async {
      // Seed and enroll with the real key.
      seedAdmin();
      final login = await adminLogin();
      final token =
          (login['body'] as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/enroll', bearerToken: token);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST', '/admin/v1/auth/mfa/confirm',
        bearerToken: token, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);

      final row = app.db.db
          .select('SELECT mfa_secret FROM admin_users WHERE id = ?', ['admin-1'])
          .first;
      final stored = row['mfa_secret'] as String;
      expect(stored.startsWith('v1:'), isTrue);

      // App with WRONG key: cannot decrypt => login must fail safely (no 500, no bypass).
      final wrongKeyApp = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaEncryptionKey: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
      );
      wrongKeyApp.db.createAdminUser(
        id: 'admin-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      wrongKeyApp.db.db.execute(
        '''UPDATE admin_users SET mfa_secret = ?, mfa_enabled_at = ? WHERE id = ?''',
        [stored, DateTime.now().toUtc().toIso8601String(), 'admin-1'],
      );
      final wrongKeyLogin = await wrongKeyApp.requestJson(
          'POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
        'otp': Totp.codeAt(secret),
      });
      expect(wrongKeyLogin['status'], 401);
      expect((wrongKeyLogin['body'] as Map<String, dynamic>)['code'],
          'invalid_credentials');
      wrongKeyApp.close();

      // App with NO key (legacy mode) but encrypted value: fail safe.
      final noKeyApp = TestApp.create(adminConsoleEnabled: true);
      noKeyApp.db.createAdminUser(
        id: 'admin-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      noKeyApp.db.db.execute(
        '''UPDATE admin_users SET mfa_secret = ?, mfa_enabled_at = ? WHERE id = ?''',
        [stored, DateTime.now().toUtc().toIso8601String(), 'admin-1'],
      );
      final noKeyLogin = await noKeyApp.requestJson(
          'POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
        'otp': Totp.codeAt(secret),
      });
      expect(noKeyLogin['status'], 401);
      expect((noKeyLogin['body'] as Map<String, dynamic>)['code'],
          'invalid_credentials');
      noKeyApp.close();
    });

    test('rotated key: decrypt with current+previous works and rewrap migrates rows to current key',
        () async {
      // Old key encrypts the secret (simulates pre-rotation data at rest).
      const oldKeyB64 = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';
      const newKeyB64 = 'QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWY=';
      final oldCipher = AdminSecretCipher(base64.decode(oldKeyB64));
      const plainSecret = 'JBSWY3DPEHPK3PXP';
      final encryptedWithOld = await oldCipher.encrypt(plainSecret);
      expect(encryptedWithOld.startsWith('v1:'), isTrue);

      // App runs with NEW current key + OLD previous key (rotation window).
      final rotatedApp = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaEncryptionKey: newKeyB64,
        adminMfaEncryptionPreviousKeys: const [oldKeyB64],
      );
      rotatedApp.db.createAdminUser(
        id: 'admin-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      rotatedApp.db.db.execute(
        '''UPDATE admin_users
           SET mfa_secret = ?, mfa_enabled_at = ?, mfa_pending_secret = NULL
           WHERE id = ?''',
        [encryptedWithOld, DateTime.now().toUtc().toIso8601String(), 'admin-1'],
      );

      // Login works because decrypt falls back to previous key.
      final login = await rotatedApp.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
        'otp': Totp.codeAt(plainSecret),
      });
      expect(login['status'], 200, reason: 'login should succeed with previous-key fallback');

      // Opportunistic rewrap should have migrated the stored secret to the current key.
      final row = rotatedApp.db.db.select(
          'SELECT mfa_secret FROM admin_users WHERE id = ?', ['admin-1']).first;
      final storedAfter = row['mfa_secret'] as String;
      expect(storedAfter.startsWith('v1:'), isTrue);
      expect(storedAfter, isNot(equals(encryptedWithOld)),
          reason: 'stored value should be re-encrypted with current key');

      // New-key-only cipher can decrypt the migrated value.
      final newOnlyCipher = AdminSecretCipher(base64.decode(newKeyB64));
      final decrypted = await newOnlyCipher.decrypt(storedAfter);
      expect(decrypted, plainSecret);

      // Old-key-only cipher must NOT decrypt the migrated value (proves rewrap).
      final oldOnlyCipher = AdminSecretCipher(base64.decode(oldKeyB64));
      final oldDecrypt = await oldOnlyCipher.decrypt(storedAfter);
      expect(oldDecrypt, '',
          reason: 'old key must not decrypt value re-encrypted with new key');

      rotatedApp.close();
    });

    test('rotation: previous key only (no current match) fails safe when key missing', () async {
      const oldKeyB64 = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';
      const newKeyB64 = 'QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWY=';
      const unrelatedKeyB64 = 'Z2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2c=';
      final oldCipher = AdminSecretCipher(base64.decode(oldKeyB64));
      const plainSecret = 'JBSWY3DPEHPK3PXP';
      final encryptedWithOld = await oldCipher.encrypt(plainSecret);

      // Configured with a current key that is not the old one and NO previous keys.
      final appNoPrevious = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaEncryptionKey: newKeyB64,
      );
      appNoPrevious.db.createAdminUser(
        id: 'admin-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      appNoPrevious.db.db.execute(
        '''UPDATE admin_users SET mfa_secret = ?, mfa_enabled_at = ? WHERE id = ?''',
        [encryptedWithOld, DateTime.now().toUtc().toIso8601String(), 'admin-1'],
      );
      final res = await appNoPrevious.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
        'otp': Totp.codeAt(plainSecret),
      });
      expect(res['status'], 401);
      expect((res['body'] as Map<String, dynamic>)['code'], 'invalid_credentials');
      appNoPrevious.close();

      // Configured with unrelated current + unrelated previous: also fails safe.
      final appWrong = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaEncryptionKey: unrelatedKeyB64,
        adminMfaEncryptionPreviousKeys: const [newKeyB64],
      );
      appWrong.db.createAdminUser(
        id: 'admin-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      appWrong.db.db.execute(
        '''UPDATE admin_users SET mfa_secret = ?, mfa_enabled_at = ? WHERE id = ?''',
        [encryptedWithOld, DateTime.now().toUtc().toIso8601String(), 'admin-1'],
      );
      final res2 = await appWrong.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
        'otp': Totp.codeAt(plainSecret),
      });
      expect(res2['status'], 401);
      expect((res2['body'] as Map<String, dynamic>)['code'], 'invalid_credentials');
      appWrong.close();
    });

    test('migration rewrap script logic: re-encrypts old-key rows and is idempotent', () async {
      const oldKeyB64 = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';
      const newKeyB64 = 'QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWY=';
      final oldCipher = AdminSecretCipher(base64.decode(oldKeyB64));
      final currentCipher = MaybeAdminSecretCipher(
        AdminSecretCipher(base64.decode(newKeyB64),
            fallbackKeys: [base64.decode(oldKeyB64)]),
      );

      const secretA = 'JBSWY3DPEHPK3PXP';
      const secretB = 'KRSXG5CTMVRXEZLU';
      final encOldA = await oldCipher.encrypt(secretA);
      final encOldB = await oldCipher.encrypt(secretB);

      // Use a DB with the rotation cipher (current+previous) so reads work.
      final db = AppDb.open(':memory:', currentCipher);
      addTearDown(db.close);
      db.createAdminUser(
        id: 'a1', username: 'a1', passwordHash: hashAdminPassword('password-123456'), role: 'owner');
      db.createAdminUser(
        id: 'a2', username: 'a2', passwordHash: hashAdminPassword('password-123456'), role: 'owner');
      db.db.execute(
        "UPDATE admin_users SET mfa_secret = ?, mfa_enabled_at = ? WHERE id = 'a1'",
        [encOldA, DateTime.now().toUtc().toIso8601String()]);
      db.db.execute(
        "UPDATE admin_users SET mfa_secret = ?, mfa_pending_secret = ?, mfa_enabled_at = ? WHERE id = 'a2'",
        [encOldA, encOldB, DateTime.now().toUtc().toIso8601String()]);

      // Simulate the rewrap migration (same logic as bin/reencrypt_admin_mfa_secrets.dart).
      final rows = db.db.select(
          "SELECT id, mfa_secret, mfa_pending_secret FROM admin_users WHERE mfa_secret IS NOT NULL OR mfa_pending_secret IS NOT NULL ORDER BY id");
      var migrated = 0;
      for (final row in rows) {
        final id = row['id'] as String;
        final updates = <String, String>{};
        for (final field in const ['mfa_secret', 'mfa_pending_secret']) {
          final stored = row[field];
          if (stored is! String || stored.isEmpty) continue;
          final result = await currentCipher.decryptFromStoreDetailed(stored);
          final value = result?.value;
          if (result == null || value == null || value.isEmpty) continue;
          final needsMigration = result.usedFallbackKey ||
              (!AdminSecretCipher.isEncryptedValue(stored) && value.isNotEmpty);
          if (!needsMigration) continue;
          updates[field] = (await currentCipher.encryptForStore(value))!;
        }
        if (updates.isNotEmpty) {
          for (final e in updates.entries) {
            db.db.execute('UPDATE admin_users SET ${e.key} = ? WHERE id = ?', [e.value, id]);
          }
          migrated++;
        }
      }
      expect(migrated, 2);

      // All stored values are now encrypted with current key.
      final newOnly = MaybeAdminSecretCipher(AdminSecretCipher(base64.decode(newKeyB64)));
      final oldOnly = MaybeAdminSecretCipher(AdminSecretCipher(base64.decode(oldKeyB64)));
      for (final id in ['a1', 'a2']) {
        final row = db.db.select('SELECT mfa_secret, mfa_pending_secret FROM admin_users WHERE id = ?', [id]).first;
        final ms = row['mfa_secret'] as String;
        expect(await newOnly.decryptFromStore(ms), isNotEmpty);
        expect(await oldOnly.decryptFromStore(ms), '', reason: 'old key must not decrypt migrated secret for $id');
      }
      final a2 = db.db.select('SELECT mfa_pending_secret FROM admin_users WHERE id = ?', ['a2']).first;
      expect(await newOnly.decryptFromStore(a2['mfa_pending_secret'] as String), secretB);

      // Idempotent: second pass migrates nothing.
      final rows2 = db.db.select(
          "SELECT id, mfa_secret, mfa_pending_secret FROM admin_users WHERE mfa_secret IS NOT NULL OR mfa_pending_secret IS NOT NULL ORDER BY id");
      var migrated2 = 0;
      for (final row in rows2) {
        for (final field in const ['mfa_secret', 'mfa_pending_secret']) {
          final stored = row[field];
          if (stored is! String || stored.isEmpty) continue;
          final result = await currentCipher.decryptFromStoreDetailed(stored);
          final value = result?.value;
          if (result == null || value == null || value.isEmpty) continue;
          final needsMigration = result.usedFallbackKey ||
              (!AdminSecretCipher.isEncryptedValue(stored) && value.isNotEmpty);
          if (needsMigration) migrated2++;
        }
      }
      expect(migrated2, 0);
    });
  });

  group('Admin MFA lockout + owner reset', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(
        adminConsoleEnabled: true,
        adminMfaMaxAttempts: 3,
        adminMfaLockMinutes: 15,
      );
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner',
        String password = 'owner-password-123',
        String? otp}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });
    }

    Future<String> loginToken({String? otp}) async {
      final res = await adminLogin(otp: otp);
      expect(res['status'], 200);
      return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
    }

    Future<({String token, String secret, List<String> recoveryCodes})>
        enrollAndConfirm({
      String username = 'owner',
      String password = 'owner-password-123',
    }) async {
      final token = await loginToken();
      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      final secret =
          ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': Totp.codeAt(secret)},
      );
      expect(confirm['status'], 200);
      final codes = ((confirm['body'] as Map<String, dynamic>)['recovery_codes']
              as List)
          .cast<String>();
      return (token: token, secret: secret, recoveryCodes: codes);
    }

    test('failed MFA login attempts lock admin and do not leak counters', () async {
      seedAdmin();
      final setup = await enrollAndConfirm();

      for (var i = 0; i < 3; i++) {
        final res = await adminLogin(otp: '000000');
        expect(res['status'], 401);
        expect((res['body'] as Map<String, dynamic>)['code'], 'invalid_credentials');
        final raw = jsonEncode(res['body']);
        expect(raw.contains('mfa_failed_attempts'), isFalse);
        expect(raw.contains('mfa_locked_until'), isFalse);
        expect(raw.contains('attempt'), isFalse);
      }

      // Now locked: even a valid recovery code is rejected with mfa_locked.
      final locked = await adminLogin(otp: setup.recoveryCodes.first);
      expect(locked['status'], 429);
      final body = locked['body'] as Map<String, dynamic>;
      expect(body['code'], 'mfa_locked');
      expect((body['error'] as String).toLowerCase().contains('locked'), isTrue);
      final raw = jsonEncode(body);
      expect(raw.contains('mfa_failed_attempts'), isFalse);
      expect(raw.contains('mfa_locked_until'), isFalse);
      expect(raw.contains('attempt'), isFalse);

      // Recovery code was NOT consumed while locked.
      final stillUnused = app.db.countUnusedAdminRecoveryCodes('admin-1');
      expect(stillUnused, 8);
    });

    test('successful MFA login clears failed-attempt counter', () async {
      seedAdmin();
      final setup = await enrollAndConfirm();

      // Two failures (below max 3).
      expect((await adminLogin(otp: '000000'))['status'], 401);
      expect((await adminLogin(otp: '000000'))['status'], 401);

      // Successful login via recovery code clears counter.
      final ok = await adminLogin(otp: setup.recoveryCodes.first);
      expect(ok['status'], 200);

      // Two more failures should not lock (counter was cleared).
      expect((await adminLogin(otp: '000000'))['status'], 401);
      expect((await adminLogin(otp: '000000'))['status'], 401);
      final stillNotLocked = await adminLogin(otp: setup.recoveryCodes[1]);
      expect(stillNotLocked['status'], 200);
    });

    test('lockout applies to confirm/disable/regenerate MFA endpoints', () async {
      seedAdmin();
      final token = await loginToken();

      // Confirm lockout.
      final enroll = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/enroll',
        bearerToken: token,
      );
      expect(enroll['status'], 200);
      for (var i = 0; i < 3; i++) {
        final bad = await app.requestJson(
          'POST',
          '/admin/v1/auth/mfa/confirm',
          bearerToken: token,
          body: {'code': '000000'},
        );
        expect(bad['status'], 400);
        expect((bad['body'] as Map<String, dynamic>)['code'], 'invalid_code');
      }
      final lockedConfirm = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/confirm',
        bearerToken: token,
        body: {'code': '000000'},
      );
      expect(lockedConfirm['status'], 429);
      expect((lockedConfirm['body'] as Map<String, dynamic>)['code'], 'mfa_locked');

      // Disable/regenerate lockout on a fresh MFA-enabled admin.
      seedAdmin(id: 'admin-2', username: 'owner2', password: 'owner-password-456');
      final login2 = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner2',
        'password': 'owner-password-456',
      });
      final token2 = (login2['body'] as Map<String, dynamic>)['accessToken'] as String;
      final enroll2 = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll', bearerToken: token2);
      final secret2 = ((enroll2['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm2 = await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: token2, body: {'code': Totp.codeAt(secret2)});
      expect(confirm2['status'], 200);
      final codes2 = ((confirm2['body'] as Map<String, dynamic>)['recovery_codes'] as List).cast<String>();

      // Fail regenerate until locked.
      for (var i = 0; i < 3; i++) {
        final bad = await app.requestJson(
          'POST',
          '/admin/v1/auth/mfa/recovery-codes/regenerate',
          bearerToken: token2,
          body: {'code': '000000', 'reason': 'rotate'},
        );
        expect(bad['status'], 400);
      }
      final lockedRegen = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/recovery-codes/regenerate',
        bearerToken: token2,
        body: {'code': codes2.first, 'reason': 'rotate'},
      );
      expect(lockedRegen['status'], 429);
      expect((lockedRegen['body'] as Map<String, dynamic>)['code'], 'mfa_locked');

      // Disable also locked for same admin.
      final lockedDisable = await app.requestJson(
        'POST',
        '/admin/v1/auth/mfa/disable',
        bearerToken: token2,
        body: {'code': codes2[1], 'reason': 'cleanup'},
      );
      expect(lockedDisable['status'], 429);
      expect((lockedDisable['body'] as Map<String, dynamic>)['code'], 'mfa_locked');

      // No secrets leaked in responses.
      final combined = jsonEncode({
        'lockedRegen': lockedRegen['body'],
        'lockedDisable': lockedDisable['body'],
      });
      expect(combined.contains('secret_base32'), isFalse);
      expect(combined.contains('otpauth_uri'), isFalse);
      expect(combined.contains('recovery_codes'), isFalse);
      expect(combined.contains('mfa_secret'), isFalse);
    });

    test('owner can change admin user role (happy path, no-op, invalid, non-owner forbidden)', () async {
      seedAdmin(id: 'owner-1', username: 'owner', password: 'owner-password-123', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');

      final ownerLogin = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
      });
      expect(ownerLogin['status'], 200);
      final ownerToken =
          (ownerLogin['body'] as Map<String, dynamic>)['accessToken'] as String;

      // Create a target admin to mutate.
      final create = await app.requestJson(
        'POST',
        '/admin/v1/admin-users',
        bearerToken: ownerToken,
        body: {
          'username': 'aud1',
          'password': 'aud-password-123',
          'role': 'auditor',
          'reason': 'create auditor',
        },
      );
      expect(create['status'], 201);
      final audId =
          ((create['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>)['id'] as String;

      // Non-owner forbidden.
      final opsLogin = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
      });
      final opsToken = (opsLogin['body'] as Map<String, dynamic>)['accessToken'] as String;
      final denied = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/$audId/role',
        bearerToken: opsToken,
        body: {'role': 'ops', 'reason': 'should not work'},
      );
      expect(denied['status'], 403);

      // Invalid role.
      final badRole = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/$audId/role',
        bearerToken: ownerToken,
        body: {'role': 'superadmin', 'reason': 'bad role'},
      );
      expect(badRole['status'], 400);

      // Happy path: auditor -> support_readonly, revokes target sessions.
      final audLogin = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'aud1',
        'password': 'aud-password-123',
      });
      expect(audLogin['status'], 200);
      final audToken =
          (audLogin['body'] as Map<String, dynamic>)['accessToken'] as String;
      final changed = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/$audId/role',
        bearerToken: ownerToken,
        body: {'role': 'support_readonly', 'reason': 'least privilege'},
      );
      expect(changed['status'], 200);
      final changedBody = changed['body'] as Map<String, dynamic>;
      expect(changedBody['ok'], isTrue);
      expect(changedBody['sessionsRevoked'], isTrue);
      expect((changedBody['admin'] as Map<String, dynamic>)['role'], 'support_readonly');

      // Target session should be revoked by privilege change.
      final meAfter = await app.requestJson('GET', '/admin/v1/me', bearerToken: audToken);
      expect(meAfter['status'], 401);

      // Same-role/no-op: no session revocation, returns noop.
      final ownerToken2 = (await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
      }))['body']['accessToken'] as String;
      final same = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/$audId/role',
        bearerToken: ownerToken2,
        body: {'role': 'support_readonly', 'reason': 'confirm same role'},
      );
      expect(same['status'], 200);
      final sameBody = same['body'] as Map<String, dynamic>;
      expect(sameBody['ok'], isTrue);
      expect(sameBody['sessionsRevoked'], isFalse);
      expect(sameBody['noop'], isTrue);

      // Audit contains role change entries.
      final audit = await app.requestJson(
        'GET',
        '/admin/v1/audit?action=admin.admin_user.role_change&limit=50',
        bearerToken: ownerToken2,
      );
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.any((e) => e['targetId'] == audId && e['outcome'] == 'success'), isTrue);
      final deniedAudit = await app.requestJson(
        'GET',
        '/admin/v1/audit?action=admin.authz.denied&limit=50',
        bearerToken: ownerToken2,
      );
      expect(deniedAudit['status'], 200);
      final deniedItems = ((deniedAudit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(
        deniedItems.any((e) => e['targetId'] == audId),
        isTrue,
      );
    });

    test('owner can list admin users and reset MFA; non-owner denied', () async {
      seedAdmin(id: 'owner-1', username: 'owner', password: 'owner-password-123', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');

      // Give ops an MFA-enabled account so reset is meaningful.
      final opsLogin = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
      });
      final opsToken = (opsLogin['body'] as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll', bearerToken: opsToken);
      final secret = ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: opsToken, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);

      final ownerToken = await loginToken();

      // Owner can list admin users (metadata only, no secrets).
      final list = await app.requestJson('GET', '/admin/v1/admin-users', bearerToken: ownerToken);
      expect(list['status'], 200);
      final items = ((list['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.length, 2);
      final opsRow = items.firstWhere((e) => e['id'] == 'ops-1');
      expect(opsRow['username'], 'ops1');
      expect(opsRow['role'], 'ops');
      expect(opsRow['mfa_enabled'], isTrue);
      expect(opsRow.containsKey('password_hash'), isFalse);
      expect(opsRow.containsKey('mfa_secret'), isFalse);
      expect(opsRow.containsKey('mfa_pending_secret'), isFalse);
      expect(opsRow.containsKey('mfa_failed_attempts'), isFalse);
      expect(opsRow.containsKey('mfa_locked_until'), isFalse);

      final listJson = jsonEncode(list['body']);
      expect(listJson.contains('secret_base32'), isFalse);
      expect(listJson.contains('otpauth_uri'), isFalse);
      expect(listJson.contains('mfa_secret'), isFalse);
      expect(listJson.contains('password_hash'), isFalse);

      // Non-owner (ops) can read admin users list (admin.users.read) but cannot reset MFA.
      final opsLogin2 = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
        'otp': ((confirm['body'] as Map<String, dynamic>)['recovery_codes'] as List).first,
      });
      expect(opsLogin2['status'], 200);
      final opsToken2 = (opsLogin2['body'] as Map<String, dynamic>)['accessToken'] as String;
      final opsList = await app.requestJson('GET', '/admin/v1/admin-users', bearerToken: opsToken2);
      expect(opsList['status'], 200);

      final opsReset = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/owner-1/reset-mfa',
        bearerToken: opsToken2,
        body: {'reason': 'nope'},
      );
      expect(opsReset['status'], 403);
      expect((opsReset['body'] as Map<String, dynamic>)['code'], 'forbidden');

      // Missing reason rejected.
      final missingReason = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/ops-1/reset-mfa',
        bearerToken: ownerToken,
        body: {},
      );
      expect(missingReason['status'], 400);

      // Owner resets ops MFA: clears state, revokes sessions, audited, no secrets returned.
      final reset = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/ops-1/reset-mfa',
        bearerToken: ownerToken,
        body: {'reason': 'lost device'},
      );
      expect(reset['status'], 200);
      final resetBody = reset['body'] as Map<String, dynamic>;
      expect(resetBody['ok'], isTrue);
      expect(resetBody['sessionsRevoked'], isTrue);
      final resetAdmin = resetBody['admin'] as Map<String, dynamic>;
      expect(resetAdmin['id'], 'ops-1');
      expect(resetAdmin['mfa_enabled'], isFalse);
      final resetJson = jsonEncode(resetBody);
      expect(resetJson.contains('secret_base32'), isFalse);
      expect(resetJson.contains('otpauth_uri'), isFalse);
      expect(resetJson.contains('mfa_secret'), isFalse);
      expect(resetJson.contains('mfa_pending_secret'), isFalse);
      expect(resetJson.contains('password_hash'), isFalse);

      // Target sessions revoked (opsToken2 no longer works).
      final me = await app.requestJson('GET', '/admin/v1/me', bearerToken: opsToken2);
      expect(me['status'], 401);

      // Target can login without OTP now; MFA state cleared.
      final opsLoginAfter = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
      });
      expect(opsLoginAfter['status'], 200);
      expect((opsLoginAfter['body'] as Map<String, dynamic>)['mfa_required'], isFalse);

      // Audit recorded.
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: ownerToken);
      expect(audit['status'], 200);
      final auditItems = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      final resetAudit = auditItems.firstWhere(
        (e) => e['action'] == 'admin.mfa.reset' && e['outcome'] == 'success',
      );
      expect(resetAudit['targetId'], 'ops-1');
      expect(resetAudit['reason'], 'lost device');
      expect(resetAudit['actorAdminId'], 'owner-1');
      final meta = jsonDecode(resetAudit['metadataJson'] as String) as Map<String, dynamic>;
      expect(meta['sessionsRevoked'], isTrue);
      expect(meta.containsKey('secret_base32'), isFalse);

      // DB confirms secrets/codes/lockout cleared.
      final row = app.db.db.select(
          'SELECT mfa_secret, mfa_pending_secret, mfa_enabled_at, mfa_last_used_step, mfa_failed_attempts, mfa_locked_until FROM admin_users WHERE id = ?',
          ['ops-1']).first;
      expect(row['mfa_secret'], isNull);
      expect(row['mfa_pending_secret'], isNull);
      expect(row['mfa_enabled_at'], isNull);
      expect(row['mfa_last_used_step'], isNull);
      expect(row['mfa_failed_attempts'], 0);
      expect(row['mfa_locked_until'], isNull);
      final codesLeft = app.db.countUnusedAdminRecoveryCodes('ops-1');
      expect(codesLeft, 0);
    });

    test('owner reset clears lockout so admin can use MFA again', () async {
      seedAdmin(id: 'owner-1', username: 'owner', password: 'owner-password-123', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');

      final opsLogin = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
      });
      final opsToken = (opsLogin['body'] as Map<String, dynamic>)['accessToken'] as String;
      final enroll = await app.requestJson('POST', '/admin/v1/auth/mfa/enroll', bearerToken: opsToken);
      final secret = ((enroll['body'] as Map<String, dynamic>)['secret_base32'] as String);
      final confirm = await app.requestJson('POST', '/admin/v1/auth/mfa/confirm',
          bearerToken: opsToken, body: {'code': Totp.codeAt(secret)});
      expect(confirm['status'], 200);

      // Lock the ops account.
      for (var i = 0; i < 3; i++) {
        await app.requestJson('POST', '/admin/v1/auth/login', body: {
          'username': 'ops1',
          'password': 'ops-password-123',
          'otp': '000000',
        });
      }
      final locked = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
        'otp': '000000',
      });
      expect(locked['status'], 429);
      expect((locked['body'] as Map<String, dynamic>)['code'], 'mfa_locked');

      // Owner resets MFA (and lockout).
      final ownerToken = await loginToken();
      final reset = await app.requestJson(
        'POST',
        '/admin/v1/admin-users/ops-1/reset-mfa',
        bearerToken: ownerToken,
        body: {'reason': 'unlock and reset'},
      );
      expect(reset['status'], 200);

      // Ops can log in again (no MFA now, lockout cleared).
      final after = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'ops1',
        'password': 'ops-password-123',
      });
      expect(after['status'], 200);
      expect((after['body'] as Map<String, dynamic>)['mfa_required'], isFalse);
    });
  });

  group('Admin console audit filters/export/metrics/config', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<String> loginToken({
      String username = 'owner',
      String password = 'owner-password-123',
    }) async {
      final res = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
      });
      expect(res['status'], 200);
      return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
    }

    Future<Map<String, dynamic>> registerUser(String username, String password) {
      return app.requestJson('POST', '/api/auth/register', body: {
        'username': username,
        'password': password,
        'deviceId': 'dev-1',
        'deviceName': 'Pixel',
      });
    }

    test('audit list supports filters and validates params', () async {
      seedAdmin(id: 'owner-1', username: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      final ownerToken = await loginToken(username: 'owner');

      // Generate some audit rows by doing actions.
      final reg = await registerUser('alice@example.com', 'password123');
      final userId = ((reg['body'] as Map<String, dynamic>)['user']
          as Map<String, dynamic>)['id'] as String;
      final disable = await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/disable',
        bearerToken: ownerToken,
        body: {'reason': 'test'},
      );
      expect(disable['status'], 200);

      final filtered = await app.requestJson(
        'GET',
        '/admin/v1/audit?action=admin.user.disable&targetId=$userId&outcome=success&limit=10&offset=0',
        bearerToken: ownerToken,
      );
      expect(filtered['status'], 200);
      final body = filtered['body'] as Map<String, dynamic>;
      final items = (body['items'] as List).cast<Map<String, dynamic>>();
      expect(items, isNotEmpty);
      expect(items.every((e) => e['action'] == 'admin.user.disable'), isTrue);
      expect(items.every((e) => e['targetId'] == userId), isTrue);
      expect(items.every((e) => e['outcome'] == 'success'), isTrue);
      expect(body['filters'], isA<Map<String, dynamic>>());
      expect((body['filters'] as Map<String, dynamic>)['action'], 'admin.user.disable');

      // actorAdminId filter
      final byActor = await app.requestJson(
        'GET',
        '/admin/v1/audit?actorAdminId=owner-1&limit=50',
        bearerToken: ownerToken,
      );
      expect(byActor['status'], 200);
      final byActorItems = ((byActor['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(byActorItems, isNotEmpty);
      expect(byActorItems.every((e) => e['actorAdminId'] == 'owner-1'), isTrue);

      // targetType filter
      final byType = await app.requestJson(
        'GET',
        '/admin/v1/audit?targetType=user&limit=50',
        bearerToken: ownerToken,
      );
      expect(byType['status'], 200);
      final byTypeItems = ((byType['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(byTypeItems, isNotEmpty);
      expect(byTypeItems.every((e) => e['targetType'] == 'user'), isTrue);

      // from/to filter (wide range includes items; future range excludes)
      final from = Uri.encodeQueryComponent('2000-01-01T00:00:00Z');
      final to = Uri.encodeQueryComponent('2100-01-01T00:00:00Z');
      final ranged = await app.requestJson(
        'GET',
        '/admin/v1/audit?from=$from&to=$to&limit=10',
        bearerToken: ownerToken,
      );
      expect(ranged['status'], 200);
      expect(((ranged['body'] as Map<String, dynamic>)['items'] as List), isNotEmpty);

      final futureFrom = Uri.encodeQueryComponent('2099-01-01T00:00:00Z');
      final future = await app.requestJson(
        'GET',
        '/admin/v1/audit?from=$futureFrom&limit=10',
        bearerToken: ownerToken,
      );
      expect(future['status'], 200);
      expect(((future['body'] as Map<String, dynamic>)['items'] as List), isEmpty);

      // Invalid params
      final badLimit = await app.requestJson('GET', '/admin/v1/audit?limit=9999',
          bearerToken: ownerToken);
      expect(badLimit['status'], 400);
      final badFrom = await app.requestJson('GET', '/admin/v1/audit?from=nope',
          bearerToken: ownerToken);
      expect(badFrom['status'], 400);
      final badAction = await app.requestJson('GET', '/admin/v1/audit?action=bad%20action',
          bearerToken: ownerToken);
      expect(badAction['status'], 400);
    });

    test('audit export returns jsonl metadata-only and audits export action', () async {
      seedAdmin(id: 'owner-1', username: 'owner');
      final ownerToken = await loginToken(username: 'owner');

      final reg = await registerUser('bob@example.com', 'password123');
      final userId = ((reg['body'] as Map<String, dynamic>)['user']
          as Map<String, dynamic>)['id'] as String;
      await app.requestJson(
        'POST',
        '/admin/v1/users/$userId/disable',
        bearerToken: ownerToken,
        body: {'reason': 'export-test'},
      );

      final res = await app.request(
        'GET',
        '/admin/v1/audit/export?format=jsonl&action=admin.user.disable&limit=10',
        bearerToken: ownerToken,
      );
      expect(res.statusCode, 200);
      expect(res.headers['content-type'], contains('application/x-ndjson'));
      final text = await res.readAsString();
      final lines = text.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
      expect(lines, isNotEmpty);
      for (final line in lines) {
        final row = jsonDecode(line) as Map<String, dynamic>;
        expect(row['action'], 'admin.user.disable');
        expect(row.containsKey('metadataJson'), isTrue);
      }

      // No forbidden fields leaked.
      const forbidden = [
        'password',
        'password_hash',
        'accessToken',
        'refreshToken',
        'secretKey',
        'amk_cipher_text',
        'cipherText',
        'dekWrapCipherText',
        'otpauth_uri',
        'clientDataJSON',
      ];
      for (final key in forbidden) {
        expect(text.contains('"$key"'), isFalse, reason: 'export leaked $key');
      }

      // Export action was audited.
      final audit = await app.requestJson(
        'GET',
        '/admin/v1/audit?action=admin.audit.export&limit=10',
        bearerToken: ownerToken,
      );
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.any((e) => e['action'] == 'admin.audit.export' && e['outcome'] == 'success'),
          isTrue);
      final exportRow = items.firstWhere((e) => e['action'] == 'admin.audit.export');
      final meta = jsonDecode(exportRow['metadataJson'] as String) as Map<String, dynamic>;
      expect(meta['format'], 'jsonl');
      expect(meta['rowCount'], isA<int>());
      expect(meta['action'], 'admin.user.disable');
    });

    test('audit export requires export permission (ops denied, owner allowed)', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      final ownerToken = await loginToken(username: 'owner');
      final opsToken = await loginToken(username: 'ops1', password: 'ops-password-123');

      final opsRes = await app.requestJson('GET', '/admin/v1/audit/export?format=jsonl',
          bearerToken: opsToken);
      expect(opsRes['status'], 403);

      final ownerRes = await app.request(
        'GET',
        '/admin/v1/audit/export?format=jsonl&limit=1',
        bearerToken: ownerToken,
      );
      expect(ownerRes.statusCode, 200);
    });

    test('metrics endpoint returns safe counters and counts', () async {
      seedAdmin(id: 'owner-1', username: 'owner');
      final ownerToken = await loginToken(username: 'owner');
      await registerUser('carol@example.com', 'password123');

      final res = await app.requestJson('GET', '/admin/v1/metrics', bearerToken: ownerToken);
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['status'], isA<String>());
      expect(body['db'], isA<String>());
      expect(body['metrics'], isA<Map<String, dynamic>>());
      final counts = body['counts'] as Map<String, dynamic>;
      expect(counts['adminUsers'], greaterThanOrEqualTo(1));
      expect(counts['endUsers'], greaterThanOrEqualTo(1));
      expect(counts.containsKey('endUsersDisabled'), isTrue);
      expect(counts.containsKey('activeEndUserSessions'), isTrue);
      expect(counts.containsKey('activeAdminSessions'), isTrue);

      final raw = jsonEncode(body);
      const forbidden = [
        'password',
        'password_hash',
        'accessToken',
        'refreshToken',
        'secretKey',
        'cipherText',
        'amk_cipher_text',
        'dekWrapCipherText',
        'kdf_salt',
      ];
      for (final key in forbidden) {
        expect(raw.contains('"$key"'), isFalse, reason: 'metrics leaked $key');
      }
    });

    test('metrics endpoint requires metrics.read permission', () async {
      seedAdmin(id: 'support-1', username: 'support', password: 'support-password-123', role: 'support_readonly');
      final token = await loginToken(username: 'support', password: 'support-password-123');
      final res = await app.requestJson('GET', '/admin/v1/metrics', bearerToken: token);
      expect(res['status'], 403);
    });

    test('config endpoint returns safe non-secret flags', () async {
      seedAdmin(id: 'owner-1', username: 'owner');
      final ownerToken = await loginToken(username: 'owner');

      final res = await app.requestJson('GET', '/admin/v1/config', bearerToken: ownerToken);
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['adminConsoleEnabled'], isTrue);
      expect(body.containsKey('adminMfaRequired'), isTrue);
      expect(body.containsKey('adminPasskeysEnabled'), isTrue);
      expect(body['adminPasskeyRpIdSet'], isA<bool>());
      expect(body['adminPasskeyOriginsConfigured'], isA<bool>());
      expect(body['adminPasskeyOriginsCount'], isA<int>());
      expect(body['rateLimit'], isA<Map<String, dynamic>>());
      final rateLimit = body['rateLimit'] as Map<String, dynamic>;
      expect(rateLimit['adminAuth'], isA<Map<String, dynamic>>());
      expect(rateLimit['adminMfa'], isA<Map<String, dynamic>>());
      expect(rateLimit['admin'], isA<Map<String, dynamic>>());

      final raw = jsonEncode(body);
      const forbidden = [
        'adminBootstrapPassword',
        'ADMIN_BOOTSTRAP_PASSWORD',
        'ADMIN_MFA_ENCRYPTION_KEY',
        'encryptionKey',
        'password',
        'secret',
        'token',
        'redisUrl',
        'REDIS_URL',
        'databaseUrl',
        'DATABASE_URL',
        'clientDataJSON',
        'privateKey',
        // should not expose actual RP ID/origin values, only set/count flags
        '"adminPasskeyRpId"',
        '"adminPasskeyOrigins"',
      ];
      for (final key in forbidden) {
        expect(raw.contains(key), isFalse, reason: 'config leaked $key');
      }
    });

    test('config endpoint requires config read permission', () async {
      seedAdmin(id: 'support-1', username: 'support', password: 'support-password-123', role: 'support_readonly');
      final token = await loginToken(username: 'support', password: 'support-password-123');
      final res = await app.requestJson('GET', '/admin/v1/config', bearerToken: token);
      expect(res['status'], 403);
    });
  });
}
