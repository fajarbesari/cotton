import 'dart:convert';
import 'dart:io';

import 'package:cotton_backend/src/admin/admin_auth.dart';
import 'package:cotton_backend/src/admin/totp.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/email_verification.dart';
import 'package:cotton_backend/src/mailer.dart';
import 'package:cotton_backend/src/metrics.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

typedef Json = Map<String, dynamic>;

const _fakeKey = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';
const _bootstrapPassword = 'fake-bootstrap-password';
const _newPassword = 'fake-replacement-password';

/// Production settings with obviously fake secrets.
Map<String, String> _production([Map<String, String> changes = const {}]) => {
      'APP_ENV': 'production',
      'CORS_ORIGIN': 'https://console.example.com',
      'METRICS_TOKEN': 'fake-metrics-token',
      'ADMIN_CONSOLE_ENABLED': 'true',
      'ADMIN_MFA_REQUIRED': 'true',
      'ADMIN_MFA_ENCRYPTION_KEY': _fakeKey,
      'ADMIN_BOOTSTRAP_USERNAME': 'Boss',
      'ADMIN_BOOTSTRAP_PASSWORD': _bootstrapPassword,
      'IMAGE_TAG': 'sha-abc1234',
      ...changes,
    };

void main() {
  late TestApp app;

  void useApp(TestApp created) {
    app = created;
    addTearDown(app.close);
  }

  Future<({int status, Json body, String raw})> call(
      String method, String path,
      {String? token, Map<String, Object?>? body}) async {
    final res = await app.request(method, '/admin/v1$path',
        bearerToken: token, body: body);
    final raw = await res.readAsString();
    return (status: res.statusCode, body: jsonDecode(raw) as Json, raw: raw);
  }

  void seed(String id,
          {String role = 'owner', String password = 'fake-password-123'}) =>
      app.db.createAdminUser(
        id: id,
        username: id,
        passwordHash: hashAdminPassword(password),
        role: role,
      );

  Future<({int status, Json body, String raw})> login(String username,
          {String password = 'fake-password-123', String? otp}) =>
      call('POST', '/auth/login', body: {
        'username': username,
        'password': password,
        if (otp != null) 'otp': otp,
      });

  Future<String> signIn(String username,
      {String password = 'fake-password-123', String? otp}) async {
    final res = await login(username, password: password, otp: otp);
    expect(res.status, 200, reason: res.raw);
    return res.body['accessToken'] as String;
  }

  /// Turns MFA on; [used] is the code it was confirmed with.
  Future<({String secret, String used, List<String> codes})> enrol(String token) async {
    final enroll = await call('POST', '/auth/mfa/enroll', token: token);
    expect(enroll.status, 200, reason: enroll.raw);
    final secret = enroll.body['secret_base32'] as String;
    final used = Totp.codeAt(secret);
    final confirm = await call('POST', '/auth/mfa/confirm',
        token: token, body: {'code': used});
    expect(confirm.status, 200, reason: confirm.raw);
    return (
      secret: secret,
      used: used,
      codes: (confirm.body['recovery_codes'] as List).cast<String>()
    );
  }

  /// The code the authenticator shows next; the server allows one step ahead.
  String nextCode(String secret) => Totp.codeAt(secret,
      time: DateTime.now().toUtc().add(const Duration(seconds: 30)));

  void expectRefused(({int status, Json body, String raw}) res, int status,
      String code) {
    expect(res.status, status, reason: res.raw);
    expect(res.body['code'], code);
  }

  group('production config', () {
    void refuses(Map<String, String> changes, String message) => expect(
          () => AppConfig.fromEnv(_production(changes)),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains(message))),
        );

    test('starts with MFA required and a valid key', () {
      expect(AppConfig.fromEnv(_production()).version, 'sha-abc1234');
      expect(AppConfig.fromEnv(_production({'IMAGE_TAG': ''})).version, isNull);
    });

    test('refuses the console without required MFA', () {
      refuses({'ADMIN_MFA_REQUIRED': 'false'}, 'ADMIN_MFA_REQUIRED');
      refuses({'ADMIN_MFA_REQUIRED': ''}, 'ADMIN_MFA_REQUIRED');
    });

    test('refuses the console without a valid encryption key', () {
      refuses({'ADMIN_MFA_ENCRYPTION_KEY': ''}, 'ADMIN_MFA_ENCRYPTION_KEY');
      refuses({'ADMIN_MFA_ENCRYPTION_KEY': 'ZmFrZQ=='}, '32 bytes');
    });

    test('needs nothing new with the console off or outside production', () {
      const none = {'ADMIN_MFA_REQUIRED': '', 'ADMIN_MFA_ENCRYPTION_KEY': ''};
      AppConfig.fromEnv(_production({...none, 'ADMIN_CONSOLE_ENABLED': ''}));
      AppConfig.fromEnv(_production({...none, 'APP_ENV': 'development'}));
    });
  });

  group('first sign-in', () {
    late AppConfig config;

    setUp(() {
      config = AppConfig.fromEnv(_production());
      useApp(TestApp.create(adminConsoleEnabled: true, config: config));
    });

    test('bootstrap owner changes the password, enrols MFA, then works',
        () async {
      expect(bootstrapAdminOwner(app.db, config), isTrue);

      final first = await login('boss', password: _bootstrapPassword);
      expect(first.status, 200, reason: first.raw);
      expect(first.body['admin']['password_change_required'], isTrue);
      expect(first.body['admin']['mfa_enrollment_required'], isTrue);
      final token = first.body['accessToken'] as String;

      final me = await call('GET', '/me', token: token);
      expect(me.body['password_change_required'], isTrue);
      expect(me.body['mfa_enrollment_required'], isTrue);
      expect(me.body['permissions'],
          unorderedEquals(AdminPermissions.rolePermissions['owner']!));

      // Nothing else works, not even enrolment.
      for (final (method, path) in [
        ('GET', '/overview'),
        ('GET', '/users'),
        ('GET', '/me/sessions'),
        ('POST', '/admin-users'),
        ('POST', '/auth/mfa/enroll'),
        ('POST', '/auth/mfa/confirm'),
      ]) {
        expectRefused(await call(method, path, token: token), 403,
            'password_change_required');
      }

      final change = await call('POST', '/me/password', token: token, body: {
        'current_password': _bootstrapPassword,
        'new_password': _newPassword,
      });
      expect(change.status, 200, reason: change.raw);

      // Now only enrolment works.
      expectRefused(
          await call('GET', '/overview', token: token), 403, 'mfa_required');
      expectRefused(await call('POST', '/me/password', token: token), 403,
          'mfa_required');
      final mfa = await enrol(token);

      final after = await call('GET', '/me', token: token);
      expect(after.body['password_change_required'], isFalse);
      expect(after.body['mfa_enrollment_required'], isFalse);
      expect((await call('GET', '/overview', token: token)).status, 200);
      expect((await call('GET', '/users', token: token)).status, 200);

      expect(
          (await call('POST', '/auth/logout', token: token)).status, 200);
      expectRefused(await login('boss', password: _bootstrapPassword), 401,
          'invalid_credentials');
      // The code spent on enrolment is not accepted twice; the next one is.
      final reused =
          await login('boss', password: _newPassword, otp: mfa.used);
      expectRefused(reused, 401, 'invalid_credentials');
      expect(reused.body['error'], contains('already used'));
      final again = await signIn('boss',
          password: _newPassword, otp: nextCode(mfa.secret));
      expect((await call('GET', '/overview', token: again)).status, 200);
    });

    test('sign out works before the password was changed', () async {
      bootstrapAdminOwner(app.db, config);
      final token = await signIn('boss', password: _bootstrapPassword);
      expect(
          (await call('POST', '/auth/logout', token: token)).status, 200);
      expect((await call('GET', '/me', token: token)).status, 401);
    });

    test('bootstrap does nothing once an owner exists', () async {
      seed('real-owner');
      expect(bootstrapAdminOwner(app.db, config), isFalse);
      expect((await login('boss', password: _bootstrapPassword)).status, 401);

      // Also when it names the owner, or the owner is disabled.
      final same = AppConfig.fromEnv(
          _production({'ADMIN_BOOTSTRAP_USERNAME': 'real-owner'}));
      app.db.setAdminUserDisabled('real-owner', disabled: true);
      expect(bootstrapAdminOwner(app.db, same), isFalse);
      app.db.setAdminUserDisabled('real-owner', disabled: false);
      expect(
          (await login('real-owner', password: _bootstrapPassword)).status,
          401);
    });

    test('bootstrap never takes over another admin account', () {
      seed('boss', role: 'ops');
      expect(bootstrapAdminOwner(app.db, config), isFalse);
      expect(app.db.findAdminUserById('boss')!.role, 'ops');
    });
  });

  test('admins from before the column existed are not asked to change', () {
    final dir = Directory.systemTemp.createTempSync('cotton-admin-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/old.db';
    sqlite3.open(path)
      ..execute('''CREATE TABLE admin_users (
        id TEXT PRIMARY KEY, username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL, role TEXT NOT NULL,
        created_at TEXT NOT NULL)''')
      ..execute("INSERT INTO admin_users VALUES "
          "('a', 'a', 'fake', 'owner', '2026-01-01T00:00:00.000Z')")
      ..dispose();
    // Twice: the migration also has to survive the next start.
    for (var i = 0; i < 2; i++) {
      final db = AppDb.open(path);
      expect(db.findAdminUserById('a')!.mustChangePassword, isFalse);
      db.close();
    }
  });

  group('password set by an owner', () {
    setUp(() => useApp(TestApp.create(adminConsoleEnabled: true)));

    test('must be replaced after create and after reset', () async {
      seed('owner');
      final owner = await signIn('owner');
      final created = await call('POST', '/admin-users', token: owner, body: {
        'username': 'helper',
        'password': 'fake-initial-password',
        'role': 'ops',
        'reason': 'onboarding',
      });
      expect(created.status, 201, reason: created.raw);
      final id = created.body['admin']['id'] as String;

      var token = await signIn('helper', password: 'fake-initial-password');
      expectRefused(await call('GET', '/users', token: token), 403,
          'password_change_required');
      final changed = await call('POST', '/me/password', token: token, body: {
        'current_password': 'fake-initial-password',
        'new_password': _newPassword,
      });
      expect(changed.status, 200, reason: changed.raw);
      expect((await call('GET', '/users', token: token)).status, 200);

      final reset = await call('POST', '/admin-users/$id/reset-password',
          token: owner,
          body: {'password': 'fake-reset-password', 'reason': 'forgot it'});
      expect(reset.status, 200, reason: reset.raw);
      token = await signIn('helper', password: 'fake-reset-password');
      expectRefused(await call('GET', '/users', token: token), 403,
          'password_change_required');
    });

    test('an admin with MFA needs a code to replace it', () async {
      seed('owner');
      seed('helper', role: 'ops');
      final mfa = await enrol(await signIn('helper'));
      await call('POST', '/admin-users/helper/reset-password',
          token: await signIn('owner'),
          body: {'password': 'fake-reset-password', 'reason': 'forgot it'});

      final token = await signIn('helper',
          password: 'fake-reset-password', otp: mfa.codes[0]);
      final body = {
        'current_password': 'fake-reset-password',
        'new_password': _newPassword,
      };
      expectRefused(await call('POST', '/me/password', token: token, body: body),
          401, 'invalid_credentials');
      expect(
          (await call('POST', '/me/password',
                  token: token, body: {...body, 'otp': nextCode(mfa.secret)}))
              .status,
          200);
    });

    test('an owner cannot reset their own password or MFA', () async {
      seed('owner');
      final token = await signIn('owner');
      for (final (path, body) in [
        ('reset-password', {'password': _newPassword, 'reason': 'x'}),
        ('reset-mfa', {'reason': 'x'}),
      ]) {
        expectRefused(
            await call('POST', '/admin-users/owner/$path',
                token: token, body: body),
            409,
            'own_account');
      }
      expect((await login('owner')).status, 200);
    });
  });

  group('POST /me/password', () {
    setUp(() {
      useApp(TestApp.create(adminConsoleEnabled: true, adminMfaMaxAttempts: 2));
      seed('owner');
    });

    Future<({int status, Json body, String raw})> change(String token,
            {String current = 'fake-password-123',
            String next = _newPassword,
            String? otp}) =>
        call('POST', '/me/password', token: token, body: {
          'current_password': current,
          'new_password': next,
          if (otp != null) 'otp': otp,
        });

    test('keeps this session, revokes the others and is audited', () async {
      final token = await signIn('owner');
      final other = await signIn('owner');
      final res = await change(token);
      expect(res.status, 200, reason: res.raw);
      expect(res.body, {'ok': true, 'revoked_sessions': 1});
      expect((await call('GET', '/me', token: token)).status, 200);
      expect((await call('GET', '/me', token: other)).status, 401);
      expect((await login('owner')).status, 401);
      expect((await login('owner', password: _newPassword)).status, 200);

      final audit = await call('GET', '/audit?action=admin.password.change',
          token: token);
      expect(audit.body['total'], 1);
      expect(audit.body['items'][0]['outcome'], 'success');
      expect(audit.raw, isNot(contains(_newPassword)));
    });

    test('refuses wrong, weak and unchanged passwords', () async {
      final token = await signIn('owner');
      expectRefused(
          await change(token, current: 'nope'), 401, 'invalid_credentials');
      expectRefused(
          await change(token, next: 'elevenchars'), 400, 'weak_password');
      expectRefused(await change(token, next: 'fake-password-123'), 400,
          'password_unchanged');
      expect((await call('POST', '/me/password', token: token, body: {})).status,
          400);
      expect((await call('POST', '/me/password', body: {})).status, 401);
      expect((await login('owner')).status, 200);
    });

    test('locks after wrong codes, and a refused password spends no code',
        () async {
      final token = await signIn('owner');
      final mfa = await enrol(token);
      expectRefused(await change(token, next: 'short', otp: mfa.codes[0]), 400,
          'weak_password');
      expect(app.db.countUnusedAdminRecoveryCodes('owner'), 8);

      expectRefused(await change(token), 401, 'invalid_credentials');
      expectRefused(await change(token, otp: '000000'), 401,
          'invalid_credentials');
      expectRefused(
          await change(token, otp: mfa.codes[0]), 429, 'mfa_locked');
      expect((await call('GET', '/me', token: token)).status, 200);
    });

    test('shares the sign-in rate limit', () async {
      const plenty =
          RateBucketPolicy(maxRequests: 100, window: Duration(minutes: 1));
      useApp(TestApp.create(
        adminConsoleEnabled: true,
        rateLimiter: RateLimiter(
          defaultPolicy: plenty,
          adminPolicy: plenty,
          adminAuthPolicy: const RateBucketPolicy(
              maxRequests: 2, window: Duration(minutes: 1)),
        ),
      ));
      seed('owner');
      final token = await signIn('owner');
      expect((await change(token, current: 'nope')).status, 401);
      expectRefused(await change(token), 429, 'rate_limited');
      expect((await call('GET', '/me', token: token)).status, 200);
    });
  });

  test('signing in without the code asks for it and never locks', () async {
    useApp(TestApp.create(adminConsoleEnabled: true, adminMfaMaxAttempts: 2));
    seed('owner');
    final token = await signIn('owner');
    final mfa = await enrol(token);

    for (final otp in [null, '', ' ']) {
      expectRefused(await login('owner', otp: otp), 401, 'mfa_code_required');
    }
    // Only the right password gets that answer.
    expectRefused(await login('owner', password: 'nope'), 401,
        'invalid_credentials');
    expect((await login('owner', otp: mfa.codes[0])).status, 200);

    final audit = await call(
        'GET', '/audit?action=admin.login.code_required', token: token);
    expect(audit.body['total'], 3);
    expect(audit.body['items'][0]['actorUsername'], 'owner');
    expect(audit.body['items'][0]['targetUsername'], 'owner');
  });

  test('replacing an enabled authenticator needs a code from it', () async {
    useApp(TestApp.create(adminConsoleEnabled: true));
    seed('owner');
    final token = await signIn('owner');
    final mfa = await enrol(token);

    for (final body in [
      null,
      {'code': '000000'}
    ]) {
      expectRefused(
          await call('POST', '/auth/mfa/enroll', token: token, body: body),
          401,
          'invalid_credentials');
    }
    expect(app.db.findAdminUserById('owner')!.mfaPendingSecret, isNull);
    expect(
        (await call('POST', '/auth/mfa/enroll',
                token: token, body: {'code': mfa.codes[0]}))
            .status,
        200);
  });

  test('the audited address is the one Cloudflare saw', () async {
    useApp(TestApp.create(adminConsoleEnabled: true));
    seed('owner');
    await app.request('POST', '/admin/v1/auth/login', headers: {
      'x-forwarded-for': '198.51.100.1, 203.0.113.7',
      'cf-connecting-ip': '203.0.113.7',
    }, body: {
      'username': 'nobody',
      'password': 'nope'
    });
    final audit = await call('GET', '/audit?action=admin.login.failure',
        token: await signIn('owner'));
    expect(audit.body['items'][0]['ip'], '203.0.113.7');
  });

  group('console data', () {
    late AppMetrics metrics;
    late DateTime mailTime;
    final codes = <String>[];

    setUp(() {
      codes.clear();
      mailTime = DateTime.now().toUtc();
      metrics = AppMetrics();
      useApp(TestApp.create(
        adminConsoleEnabled: true,
        config: AppConfig.fromEnv({
          'ADMIN_CONSOLE_ENABLED': 'true',
          'IMAGE_TAG': 'sha-abc1234',
          'RESEND_API_KEY': 'fake-resend-key',
          'EMAIL_FROM': 'noreply@example.com',
        }),
        metrics: metrics,
        mailer: LogMailer(codes.add),
        now: () => mailTime,
      ));
      for (final role in ['owner', 'ops', 'support_readonly', 'auditor']) {
        seed(role, role: role);
      }
    });

    Future<Json> register(String email) async =>
        (await app.requestJson('POST', '/api/auth/register', body: {
          'username': email,
          'password': 'fake-user-password',
          'emailVerification': true,
        }))['body'] as Json;

    void addUser(String name, DateTime createdAt, {bool disabled = false}) {
      app.db.createUser(AuthUserRecord(
          id: name, username: name, salt: 's', passwordHash: 'fake-hash'));
      app.db.db.execute('UPDATE users SET created_at = ? WHERE id = ?',
          [createdAt.toIso8601String(), name]);
      if (disabled) app.db.disableUser(name, reason: 'test');
    }

    test('overview counts', () async {
      final now = DateTime.now().toUtc();
      addUser('today', now);
      addUser('week', now.subtract(const Duration(days: 5)), disabled: true);
      addUser('old', now.subtract(const Duration(days: 60)));
      app.db.createSession(sessionId: 's1', tokenHash: 't1', userId: 'today');
      app.db.createSession(sessionId: 's1', tokenHash: 't2', userId: 'today');
      app.db.createSession(
          sessionId: 's2',
          tokenHash: 't3',
          userId: 'today',
          ttl: const Duration(minutes: -1));
      await register('waiting@example.com');
      mailTime = now.subtract(const Duration(hours: 1));
      await register('expired@example.com');
      await login('owner', password: 'nope');
      metrics
        ..recordEmailAccepted()
        ..recordEmailAccepted()
        ..recordEmailFailed();

      final res = await call('GET', '/overview', token: await signIn('owner'));
      expect(res.status, 200, reason: res.raw);
      final body = res.body;
      expect(body.keys, [
        'generated_at', 'service', 'users', 'signups_by_day', 'registrations',
        'sessions', 'sync', 'security', 'storage', 'email', //
      ]);
      expect(body['service'], {
        'status': 'ok',
        'db': 'ok',
        'version': 'sha-abc1234',
        'started_at': isA<String>(),
        'uptime_seconds': isA<int>(),
      });
      expect(body['users'],
          {'total': 3, 'disabled': 1, 'new_24h': 1, 'new_7d': 2});
      final days = (body['signups_by_day'] as List).cast<Json>();
      expect(days, hasLength(14));
      expect(days.last,
          {'date': now.toIso8601String().substring(0, 10), 'count': 1});
      expect(days[8]['count'], 1);
      expect(days.fold<int>(0, (sum, d) => sum + (d['count'] as int)), 2);
      expect([for (final d in days) d['date']],
          [for (final d in days) d['date'] as String]..sort());
      expect(body['registrations'], {'pending': 1, 'expired': 1});
      expect(body['sessions'], {'active': 1});
      expect(body['sync'], {'notes_total': 0, 'last_received_at': null});
      expect(body['email'], {
        'configured': true,
        'accepted': 2,
        'failed': 1,
        'last_accepted_at': endsWith('Z'),
        'last_failed_at': endsWith('Z'),
      });
      expect(body['security'], {
        'mfa_required': false,
        'admins_total': 4,
        'admins_without_mfa': 4,
        'admin_login_failures_24h': 1,
      });
      expect(body['storage']['db_bytes'], greaterThan(0));
      // The public counters do not say anything about emails.
      expect(jsonEncode(metrics.toJson()), isNot(contains('mail')));
    });

    test('overview shows the last sync', () async {
      addUser('writer', DateTime.now().toUtc());
      app.db.db.execute(
          '''INSERT INTO encryptboxes (id, user_id, algorithm, cipher_text, nonce, mac, received_at, deleted_at)
             VALUES ('n1', 'writer', 'a', 'fake-cipher', 'n', 'm', 1700000000000000, NULL),
                    ('n2', 'writer', 'a', 'fake-cipher', 'n', 'm', 1600000000000000, '2026-01-01')''');
      final res = await call('GET', '/overview', token: await signIn('owner'));
      expect(res.body['sync'], {
        'notes_total': 1,
        'last_received_at': '2023-11-14T22:13:20.000Z',
      });
    });

    test('permissions per role', () async {
      await register('someone@example.com');
      const allowed = {
        'owner': (overview: 200, list: 200, cancel: 404),
        'ops': (overview: 200, list: 200, cancel: 404),
        'support_readonly': (overview: 403, list: 200, cancel: 404),
        'auditor': (overview: 200, list: 403, cancel: 403),
      };
      for (final MapEntry(key: role, value: expected) in allowed.entries) {
        final token = await signIn(role);
        final me = await call('GET', '/me', token: token);
        expect(me.body['permissions'],
            unorderedEquals(AdminPermissions.rolePermissions[role]!));
        expect((await call('GET', '/overview', token: token)).status,
            expected.overview);
        expect((await call('GET', '/registrations/pending', token: token)).status,
            expected.list);
        final cancel = await call(
            'POST', '/registrations/pending/unknown/cancel',
            token: token, body: {'reason': 'test'});
        expect(cancel.status, expected.cancel);
        expect(cancel.body['code'],
            expected.cancel == 404 ? 'not_found' : 'forbidden');
      }
      for (final path in ['/overview', '/registrations/pending']) {
        expect((await call('GET', path)).status, 401);
      }
      final denied = await call('GET', '/audit?action=admin.authz.denied',
          token: await signIn('owner'));
      expect(denied.body['total'], 1);
    });

    test('pending registrations: list, search, cancel', () async {
      final waiting = await register('waiting_1@example.com');
      final locked = await register('locked@example.com');
      for (var i = 0; i < EmailVerification.maxAttempts; i++) {
        app.db.countPendingRegistrationAttempt(
            locked['verificationId'] as String);
      }
      mailTime = mailTime.subtract(const Duration(hours: 1));
      await register('expired@example.com');

      final token = await signIn('support_readonly');
      final all = await call('GET', '/registrations/pending', token: token);
      expect(all.status, 200, reason: all.raw);
      expect(all.body['total'], 3);
      final byEmail = {
        for (final item in (all.body['items'] as List).cast<Json>())
          item['email']: item
      };
      expect(byEmail['expired@example.com']!['status'], 'expired');
      expect(byEmail['locked@example.com']!['status'], 'locked');
      final item = byEmail['waiting_1@example.com']!;
      expect(item, {
        'id': isA<String>(),
        'email': 'waiting_1@example.com',
        'status': 'waiting',
        'attempts': 0,
        'max_attempts': 5,
        'send_count': 1,
        'last_sent_at': endsWith('Z'),
        'expires_at': endsWith('Z'),
      });

      // No secrets: not the real id, not the code, not a hash.
      expect(all.raw, isNot(contains(waiting['verificationId'])));
      expect(all.raw, isNot(contains('hash')));
      expect(all.raw, isNot(contains('argon2')));
      for (final line in codes) {
        expect(all.raw, isNot(contains('"${line.split(' ').last}"')));
      }
      // The listed id is useless on the public endpoints.
      expect(
          (await app.requestJson('POST', '/api/auth/register/resend',
              body: {'verificationId': item['id']}))['status'],
          410);

      final page = await call('GET', '/registrations/pending?limit=1&offset=1',
          token: token);
      expect(page.body['items'], hasLength(1));
      expect(page.body['total'], 3);
      final found = await call('GET', '/registrations/pending?query=G_1',
          token: token);
      expect(found.body['total'], 1);
      expect(
          (await call('GET', '/registrations/pending?query=%25', token: token))
              .body['total'],
          0);
      expect(
          (await call('GET', '/registrations/pending?limit=0', token: token))
              .status,
          400);

      final path = '/registrations/pending/${item['id']}/cancel';
      expect((await call('POST', path, token: token, body: {})).status, 400);
      final cancel = await call('POST', path,
          token: token, body: {'reason': 'asked by the user'});
      expect(cancel.status, 200, reason: cancel.raw);
      expect(cancel.body, {'ok': true});
      expectRefused(await call('POST', path, token: token, body: {'reason': 'x'}),
          404, 'not_found');
      expect(app.db.pendingRegistration(waiting['verificationId'] as String),
          isNull);
      expect(app.db.pendingRegistration(locked['verificationId'] as String),
          isNotNull);

      final audit = await call('GET', '/audit?action=admin.registration.cancel',
          token: await signIn('owner'));
      expect(audit.body['total'], 1);
      expect(audit.body['items'][0]['reason'], 'asked by the user');
      expect(audit.body['items'][0]['targetId'], item['id']);
    });

    test('users: status filter and total', () async {
      final now = DateTime.now().toUtc();
      addUser('a_1', now);
      addUser('a_2', now, disabled: true);
      addUser('ab3', now);
      final token = await signIn('owner');
      Future<(int, int)> count(String query) async {
        final res = await call('GET', '/users?$query', token: token);
        expect(res.status, 200, reason: res.raw);
        expect(res.raw, isNot(contains('fake-hash')));
        return (
          res.body['total'] as int,
          (res.body['items'] as List).length
        );
      }

      expect(await count(''), (3, 3));
      expect(await count('limit=2&offset=2'), (3, 1));
      expect(await count('status=active'), (2, 2));
      expect(await count('status=disabled'), (1, 1));
      expect(await count('query=a_'), (2, 2));
      expect(await count('query=a_&status=disabled'), (1, 1));
      expect((await call('GET', '/users?status=x', token: token)).status, 400);
    });

    test('audit: total for the same filter', () async {
      for (var i = 0; i < 3; i++) {
        await login('owner', password: 'nope');
      }
      final token = await signIn('owner');
      final res = await call(
          'GET', '/audit?action=admin.login.failure&limit=2&offset=2',
          token: token);
      expect(res.body['total'], 3);
      expect(res.body['items'], hasLength(1));
    });
  });
}
