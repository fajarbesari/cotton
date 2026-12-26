import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/email.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('normalizeEmail', () {
    for (final (input, expected) in [
      ('user@example.com', 'user@example.com'),
      (
        '  User.Name+tag@Mail.Example.CO.ID ',
        'user.name+tag@mail.example.co.id'
      ),
      ("o'brien@example.org", "o'brien@example.org"),
      ('a@xn--bcher-kva.example', 'a@xn--bcher-kva.example'),
    ]) {
      test('accepts "$input"', () => expect(normalizeEmail(input), expected));
    }

    for (final input in [
      '',
      'alice',
      'alice@',
      '@example.com',
      'alice@example',
      'a@b@example.com',
      'a b@example.com',
      '.a@example.com',
      'a.@example.com',
      'a..b@example.com',
      'a@example..com',
      'a@-example.com',
      'a@example-.com',
      'a@example.c',
      'a@127.0.0.1',
      'a@example.com.',
      'a@exa_mple.com',
      'a@example.com\nx',
      '<a@example.com>',
      'é@example.com',
    ]) {
      test('rejects "${input.replaceAll('\n', r'\n')}"',
          () => expect(normalizeEmail(input), isNull));
    }

    test('enforces length limits', () {
      expect(normalizeEmail('${'a' * 64}@example.com'), isNotNull);
      expect(normalizeEmail('${'a' * 65}@example.com'), isNull);
      expect(normalizeEmail('a@${'b' * 64}.com'), isNull);
      expect(normalizeEmail('a@${'${'b' * 60}.' * 4}${'c' * 10}.com'), isNull);
    });
  });

  group('POST /api/auth/register', () {
    late TestApp app;
    setUp(() => app = TestApp.create());
    tearDown(() => app.close());

    Future<Map<String, dynamic>> post(String action, String username) =>
        app.requestJson('POST', '/api/auth/$action',
            body: {'username': username, 'password': 'password123'});

    test('rejects an invalid email and creates no account', () async {
      final res = await post('register', 'alice@example');
      expect(res['status'], 400);
      expect((res['body'] as Map)['code'], 'invalid_email');
      expect(app.db.findUserByUsername('alice@example'), isNull);
    });

    test('treats different letter case as the same account', () async {
      expect((await post('register', 'Alice@Example.com'))['status'], 201);
      final again = await post('register', 'alice@example.COM');
      expect(again['status'], 409);
      expect((again['body'] as Map)['code'], 'email_taken');
      expect((await post('login', 'ALICE@example.com'))['status'], 200);
    });

    test('accounts created with a plain username can still log in', () async {
      app.db.createUser(AuthUserRecord(
        id: randomHex(16),
        username: 'olduser',
        salt: randomHex(16),
        passwordHash: hashPassword('password123'),
      ));
      expect((await post('login', 'olduser'))['status'], 200);
    });
  });
}
