import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/http.dart';
import 'package:cotton_backend/src/mailer.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

class FakeMailer implements Mailer {
  final sent = <({String to, String code})>[];
  bool failing = false;

  @override
  Future<void> sendVerificationCode({
    required String to,
    required String code,
    required Duration validFor,
  }) async {
    if (failing) throw MailerException('status 429 daily_quota_exceeded');
    sent.add((to: to, code: code));
  }
}

const email = 'alice@example.com';

void main() {
  group('registration with email verification', () {
    late TestApp app;
    late FakeMailer mailer;
    late DateTime now;

    setUp(() {
      mailer = FakeMailer();
      now = DateTime.utc(2027, 1, 1, 12);
      app = TestApp.create(mailer: mailer, now: () => now);
    });
    tearDown(() => app.close());

    Future<({int status, Map<String, dynamic> body})> post(
        String path, Map<String, Object?> body) async {
      final res = await app.requestJson('POST', '/api/auth/$path', body: body);
      return (
        status: res['status'] as int,
        body: res['body'] as Map<String, dynamic>
      );
    }

    Future<({int status, Map<String, dynamic> body})> register(
            {String password = 'password123'}) =>
        post('register', {
          'username': email,
          'password': password,
          'emailVerification': true,
        });
    Future<({int status, Map<String, dynamic> body})> verify(
            Object? id, String code) =>
        post('register/verify', {'verificationId': id, 'code': code});
    Future<int> login([String password = 'password123']) async =>
        (await post('login', {'username': email, 'password': password})).status;
    String wrong(String code) => code == '000000' ? '000001' : '000000';

    test('the account exists only after the code is confirmed', () async {
      final started = await register();
      expect(started.status, 202);
      expect(started.body, isNot(contains('accessToken')));
      expect(jsonEncode(started.body), isNot(contains(mailer.sent.single.code)));
      expect(mailer.sent.single.to, email);
      expect(mailer.sent.single.code, matches(r'^\d{6}$'));
      expect(app.db.findUserByUsername(email), isNull);
      expect(await login(), 401);

      final id = started.body['verificationId'];
      final done = await verify(id, mailer.sent.single.code);
      expect(done.status, 201);
      final sessions = await app.requestJson('GET', '/api/auth/sessions',
          bearerToken: done.body['accessToken'] as String);
      expect(sessions['status'], 200);
      expect(await login(), 200);
      expect((await register()).status, 409);

      // The code is spent.
      expect((await verify(id, mailer.sent.single.code)).status, 410);
    });

    test('neither the code nor the password is stored in plain text', () async {
      await register();
      final row =
          app.db.db.select('SELECT * FROM pending_registrations').single;
      expect(row.values, isNot(contains(mailer.sent.single.code)));
      expect(row.values.join(' '), isNot(contains('password123')));
    });

    test('five wrong codes void the right one', () async {
      final id = (await register()).body['verificationId'];
      final code = mailer.sent.single.code;
      for (var i = 0; i < 4; i++) {
        final res = await verify(id, wrong(code));
        expect((res.status, res.body['code']), (400, 'invalid_code'));
      }
      expect((await verify(id, wrong(code))).body['code'], 'code_expired');
      expect((await verify(id, code)).body['code'], 'code_expired');
      expect(app.db.findUserByUsername(email), isNull);
    });

    test('a code expires, and a new one replaces the old', () async {
      final id = (await register()).body['verificationId'];
      now = now.add(const Duration(minutes: 15));
      expect((await verify(id, mailer.sent[0].code)).body['code'],
          'code_expired');

      final again = await post('register/resend', {'verificationId': id});
      expect(again.status, 202);
      expect(again.body['verificationId'], id);
      if (mailer.sent[0].code != mailer.sent[1].code) {
        expect((await verify(id, mailer.sent[0].code)).status, 400);
      }
      expect((await verify(id, mailer.sent[1].code)).status, 201);
    });

    test("a stranger's registration cannot use the owner's code", () async {
      final owner = await register(password: 'owner-password');
      now = now.add(const Duration(minutes: 2));
      final stranger = await register(password: 'stranger-password');

      // The owner gets both codes but holds only their own registration.
      final ownerId = owner.body['verificationId'];
      if (mailer.sent[0].code != mailer.sent[1].code) {
        expect((await verify(ownerId, mailer.sent[1].code)).status, 400);
      }
      expect((await verify(ownerId, mailer.sent[0].code)).status, 201);
      expect(await login('owner-password'), 200);
      expect(await login('stranger-password'), 401);
      expect(
          (await verify(
                  stranger.body['verificationId'], mailer.sent[1].code))
              .status,
          410);
    });

    test('limits how often an address gets email', () async {
      expect((await register()).status, 202);
      final soon = await register();
      expect((soon.status, soon.body['code']), (429, 'code_recently_sent'));
      expect(soon.body['retryAfterSeconds'], 60);

      for (var i = 0; i < 4; i++) {
        now = now.add(const Duration(minutes: 1));
        expect((await register()).status, 202);
      }
      now = now.add(const Duration(minutes: 1));
      expect((await register()).body['retryAfterSeconds'], 59 * 60);
      expect(mailer.sent, hasLength(5));

      now = now.add(const Duration(hours: 1));
      expect((await register()).status, 202);
    });

    test('parallel requests send one email', () async {
      final all = await Future.wait([for (var i = 0; i < 5; i++) register()]);
      expect(all.where((r) => r.status == 202), hasLength(1));
      expect(mailer.sent, hasLength(1));
    });

    test('a failed send leaves nothing behind and can be retried', () async {
      mailer.failing = true;
      final res = await register();
      expect((res.status, res.body['code']), (503, 'email_unavailable'));
      mailer.failing = false;
      final id = (await register()).body['verificationId'];

      // A failed resend keeps the code that did arrive.
      now = now.add(const Duration(minutes: 1));
      mailer.failing = true;
      expect((await post('register/resend', {'verificationId': id})).status,
          503);
      expect((await verify(id, mailer.sent.single.code)).status, 201);
    });

    test('unfinished registrations are forgotten after a day', () async {
      final id = (await register()).body['verificationId'];
      now = now.add(const Duration(hours: 25));
      expect(
          (await post('register/resend', {'verificationId': id})).body['code'],
          'registration_expired');
      await register();
      expect(app.db.db.select('SELECT id FROM pending_registrations'),
          hasLength(1));
    });

    test('an app that cannot ask for the code is refused, without an email',
        () async {
      final res = await post(
          'register', {'username': email, 'password': 'password123'});
      expect((res.status, res.body['code']), (403, 'verification_required'));
      expect(mailer.sent, isEmpty);
    });

    test('bad input is refused', () async {
      expect((await verify(null, '123456')).status, 400);
      expect((await verify('unknown', '123456')).status, 410);
      expect((await verify('unknown', '')).status, 400);
      expect((await post('register/resend', {'verificationId': 'x'})).status,
          410);
    });
  });

  test('without a mailer an account is created at once', () async {
    final app = TestApp.create();
    addTearDown(app.close);
    final res = await app.requestJson('POST', '/api/auth/register', body: {
      'username': email,
      'password': 'password123',
      'emailVerification': true,
    });
    expect(res['status'], 201);
  });

  group('ResendMailer', () {
    late HttpServer server;
    late Future<void> Function(HttpRequest) respond;
    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) => respond(r));
    });
    tearDown(() => server.close(force: true));

    Future<void> send(
            {Duration timeout = const Duration(seconds: 5),
            void Function(String? id)? onAccepted}) =>
        ResendMailer(
          apiKey: 're_secret',
          from: 'Cotton <noreply@example.com>',
          endpoint: Uri.parse('http://127.0.0.1:${server.port}/emails'),
          timeout: timeout,
          onAccepted: onAccepted,
        ).sendVerificationCode(
            to: email, code: '012345', validFor: const Duration(minutes: 15));

    test('sends the documented request', () async {
      late HttpHeaders headers;
      late Map<String, dynamic> body;
      respond = (r) async {
        headers = r.headers;
        body = jsonDecode(await utf8.decodeStream(r)) as Map<String, dynamic>;
        r.response.write('{"id":"1"}');
        await r.response.close();
      };
      await send();
      expect(headers.value('authorization'), 'Bearer re_secret');
      expect(headers.value('user-agent'), isNotEmpty);
      expect(headers.contentType?.mimeType, 'application/json');
      expect(body['from'], 'Cotton <noreply@example.com>');
      expect(body['to'], [email]);
      for (final part in ['subject', 'text', 'html']) {
        expect(body[part], contains('012345'));
      }
    });

    test('reports the id of an accepted email, and nothing unexpected',
        () async {
      final ids = <String?>[];
      for (final body in [
        '{"id":"49a3999c-0ce1-4ea6-ab68-afcd6dc2e794"}',
        '{"id":"to $email"}',
        'not json',
      ]) {
        respond = (r) async {
          r.response.write(body);
          await r.response.close();
        };
        await send(onAccepted: ids.add);
      }
      expect(ids, ['49a3999c-0ce1-4ea6-ab68-afcd6dc2e794', null, null]);
    });

    test('reports a refusal without the address or the key', () async {
      respond = (r) async {
        r.response.statusCode = 429;
        r.response.write(jsonEncode({
          'name': 'daily_quota_exceeded',
          'message': 'quota for $email re_secret',
        }));
        await r.response.close();
      };
      await expectLater(
          send(onAccepted: (_) => fail('refused, not accepted')),
          throwsA(isA<MailerException>().having(
              (e) => e.reason, 'reason', 'status 429 daily_quota_exceeded')));
    });

    test('gives up when there is no answer', () async {
      respond = (r) => Completer<void>().future;
      await expectLater(send(timeout: const Duration(milliseconds: 200)),
          throwsA(isA<MailerException>()));
    });
  });

  group('configuration', () {
    test('off by default, on with Resend', () {
      expect(AppConfig.fromEnv({}).resendApiKey, isNull);
      final config = AppConfig.fromEnv({
        'RESEND_API_KEY': 're_x',
        'EMAIL_FROM': 'Cotton <noreply@example.com>',
      });
      expect(config.emailFrom, 'Cotton <noreply@example.com>');
    });

    for (final (name, env) in [
      ('a key without a sender', {'RESEND_API_KEY': 're_x'}),
      ('a malformed sender', {'EMAIL_FROM': 'Cotton'}),
      (
        'printing codes in production',
        {
          'EMAIL_LOG_CODES': 'true',
          'APP_ENV': 'production',
          'CORS_ORIGIN': 'https://example.com',
        }
      ),
    ]) {
      test('rejects $name',
          () => expect(() => AppConfig.fromEnv(env), throwsFormatException));
    }
  });

  group('rate limit', () {
    Future<int> hit(RateLimiter limiter, String path,
        {Map<String, String> headers = const {}}) async {
      final res = await limiter.middleware()((_) => jsonResponse({}))(
          Request('POST', Uri.parse('http://x/$path'), headers: headers));
      return res.statusCode;
    }

    RateLimiter limiter({RateBucketPolicy? email, RateLimitStore? store}) =>
        RateLimiter(
          defaultPolicy: const RateBucketPolicy(
              maxRequests: 100, window: Duration(milliseconds: 20)),
          emailPolicy: email,
          trustProxy: true,
          store: store,
        );
    const one = RateBucketPolicy(maxRequests: 1, window: Duration(hours: 1));

    test('counts requests that send email apart from other requests',
        () async {
      final l = limiter(email: one);
      expect(await hit(l, 'api/auth/register'), 200);
      expect(await hit(l, 'api/auth/register/resend'), 429);
      expect(await hit(l, 'api/auth/register/verify'), 200);
      expect(await hit(l, 'api/auth/login'), 200);
    });

    test('short windows do not wipe the long one', () async {
      final l = limiter(email: one);
      expect(await hit(l, 'api/auth/register'), 200);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await hit(l, 'api/auth/login'), 200);
      expect(await hit(l, 'api/auth/register'), 429);
    });

    test('a made-up X-Forwarded-For does not reset the limit', () async {
      final l = limiter(email: one);
      Map<String, String> from(String fake) =>
          {'x-forwarded-for': '$fake, 203.0.113.7', 'cf-connecting-ip': '203.0.113.7'};
      expect(await hit(l, 'api/auth/register', headers: from('1.1.1.1')), 200);
      expect(await hit(l, 'api/auth/register', headers: from('2.2.2.2')), 429);
    });
  });
}
