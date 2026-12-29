import 'dart:convert';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/domain/models/login_model.dart';
import 'package:cotton/features/authentication/domain/models/register_model.dart';
import 'package:cotton/repositories/user_repository.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton/core/utils/tokenize.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeUserRepository implements UserRepository {
  final List<User> users = [];
  int nextId = 1;

  @override
  Future<User> createUser(User user) async {
    final created = user.copyWith(id: nextId++);
    users.add(created);
    return created;
  }

  @override
  Future<List<User>> get() async => List.unmodifiable(users);

  @override
  Future<User?> getById(int id) async {
    try {
      return users.firstWhere((u) => u.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<User> updateUser(User user) async {
    final idx = users.indexWhere((u) => u.id == user.id);
    if (idx == -1) throw Exception('not found');
    users[idx] = user;
    return user;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePreferences implements Preferences {
  final Map<String, String> store = {};

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<String?> get(String key) async => store[key];

  @override
  Future<bool> send(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSecureStorage implements SecureStorage {
  final Map<String, String> store = {};

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<Map<String, dynamic>> query(String passwordHash) async {
    final raw = store[passwordHash];
    if (raw == null) throw CottonException('not found');
    return (jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<bool> save(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingDeleteSecureStorage extends FakeSecureStorage {
  @override
  Future<bool> delete(String key) async {
    throw Exception('secure storage delete failed');
  }
}

class _LockedSecureStorage extends FakeSecureStorage {
  @override
  Future<String?> read(String key) async => throw StateError('locked');
}

class _FailingSendPreferences extends FakePreferences {
  @override
  Future<bool> send(String key, String value) async {
    return false;
  }
}

void main() {
  group('RegisterModel (login/register feature)', () {
    late RegisterModel model;
    setUp(() => model = RegisterModel());

    test('happy path: valid username/password returns null', () {
      expect(model.emailValidator('user@example.com', 'empty', 'invalid'), isNull);
      expect(model.passwordValidator('validPass1', 'empty', 'short'), isNull);
    });

    test('negative: null or empty returns empty message', () {
      expect(model.emailValidator(null, 'empty', 'invalid'), 'empty');
      expect(model.emailValidator('  ', 'empty', 'invalid'), 'empty');
      expect(model.passwordValidator(null, 'empty', 'short'), 'empty');
      expect(model.passwordValidator('', 'empty', 'short'), 'empty');
    });

    test('edge case: malformed email and password shorter than 8 are invalid', () {
      expect(model.emailValidator('alice', 'empty', 'invalid'), 'invalid');
      expect(model.emailValidator('alice@example', 'empty', 'invalid'), 'invalid');
      expect(model.passwordValidator('1234567', 'empty', 'short'), 'short');
      expect(model.passwordValidator('12345678', 'empty', 'short'), isNull);
    });

    test('regression: obsecureModify toggles value', () {
      final initial = model.obsecurePassword;
      final toggled = model.obsecureModify();
      expect(toggled, isNot(initial));
      expect(model.obsecurePassword, toggled);
    });
  });

  group('LoginModel (login feature)', () {
    test('happy path: default state and toggle', () {
      final model = LoginModel();
      expect(model.lang, isNull);
      expect(model.obsecurePassword, isTrue);
      expect(model.obsecureModify(), isFalse);
      expect(model.obsecurePassword, isFalse);
    });
  });

  group('AuthModel deep tests (register/login/session)', () {
    late FakeUserRepository userRepo;
    late FakePreferences prefs;
    late FakeSecureStorage secure;

    setUp(() async {
      await locator.reset();
      userRepo = FakeUserRepository();
      prefs = FakePreferences();
      secure = FakeSecureStorage();
      locator.registerSingleton<UserRepository>(userRepo);
      locator.registerSingleton<Preferences>(prefs);
      locator.registerSingleton<SecureStorage>(secure);
    });

    tearDown(() async {
      await locator.reset();
    });

    test('adoptVerified: creates the local account, session and offline login', () async {
      final model = AuthModel();
      expect(await model.existsLocally('Alice01'), isFalse);

      final user = await model.adoptVerified(
        const Login(username: ' Alice01 ', password: 'password'),
      );

      expect(user.login.username, 'Alice01');
      expect(user.login.password, isNot(contains('password')));
      expect(await model.existsLocally('alice01'), isTrue, reason: 'case is ignored');
      expect((await model.get())?.id, user.id);
      final again = await model.authentication(
        const Login(username: 'Alice01', password: 'password'),
      );
      expect(again?.id, user.id);
    });

    test('adoptVerified: an email is kept the way the backend knows it', () async {
      final user = await AuthModel().adoptVerified(
        const Login(username: ' Alice01@Example.COM ', password: 'password'),
      );
      expect(user.login.username, 'alice01@example.com');
      expect(user.firstname, 'alice01');
    });

    test('registration refuses an invalid email and creates nothing', () async {
      for (final email in ['alice01', 'alice01@example', 'a..b@example.com']) {
        await expectLater(
          AuthModel().registration(Login(username: email, password: 'password123')),
          throwsA(isA<AuthException>().having((e) => e.code, 'code', 'auth.email_invalid')),
        );
      }
      expect(userRepo.users, isEmpty);
    });

    test('login ignores letter case in the email', () async {
      final auth = AuthModel();
      final user = await auth.registration(
        const Login(username: 'alice01@example.com', password: 'password123'),
      );
      final again = await auth.authentication(
        const Login(username: 'Alice01@Example.com', password: 'password123'),
      );
      expect(again?.id, user.id);
    });

    test('a sign-out or another account in another browser tab is noticed', () async {
      final auth = AuthModel();
      expect(await auth.endedInAnotherTab(), isFalse, reason: 'signed out here');
      await auth.adoptVerified(
        const Login(username: 'alice01@example.com', password: 'password'),
      );
      expect(await auth.endedInAnotherTab(), isFalse);

      // The other tab changes the storage; this tab still knows its token.
      final hash = secure.store['PASSWORD_SECURE_KEY']!;
      secure.store['PASSWORD_SECURE_KEY'] = 'hash of bob';
      expect(await auth.endedInAnotherTab(), isTrue);
      secure.store.remove('PASSWORD_SECURE_KEY');
      expect(await auth.endedInAnotherTab(), isTrue);
      secure.store['PASSWORD_SECURE_KEY'] = hash;
      expect(await auth.endedInAnotherTab(), isFalse);
    });

    test('a storage that cannot be read does not end the session', () async {
      final auth = AuthModel();
      await auth.adoptVerified(
        const Login(username: 'alice01@example.com', password: 'password'),
      );
      await locator.unregister<SecureStorage>();
      locator.registerSingleton<SecureStorage>(_LockedSecureStorage());
      expect(await AuthModel().endedInAnotherTab(), isFalse);
    });

    test('happy path: registration creates user only (no session persisted)', () async {
      final auth = AuthModel();
      final login = const Login(username: ' Alice01@Example.com ', password: 'password123');

      final user = await auth.registration(login);

      expect(user.firstname, 'alice01');
      expect(user.login.username, 'alice01@example.com');
      expect(user.login.password, isNot('password123'));
      expect(Tokenize.isV2(user.login.password), isTrue);

      // Explicit login required: registration must not persist session keys.
      expect(secure.store['PASSWORD_SECURE_KEY'], isNull);
      expect(prefs.store['TOKEN_SECURE_KEY'], isNull);
      expect(secure.store.containsKey(user.login.password), isFalse);

      expect(userRepo.users.length, 1);
      expect(userRepo.users.first.login.username, 'alice01@example.com');
    });

    test('negative: registration fails when username already exists', () async {
      final auth = AuthModel();
      const login = Login(username: 'alice01@example.com', password: 'password123');
      userRepo.users.add(User(id: 1, login: login, firstname: 'alice01'));

      await expectLater(() => auth.registration(login), throwsA(anything));
    });

    test('edge case: registration uses salted v2 hash (not deterministic)', () async {
      final auth = AuthModel();
      const login = Login(username: 'alice01@example.com', password: 'password123');

      final user = await auth.registration(login);
      final other = await Tokenize.create('password123');

      expect(Tokenize.isV2(user.login.password), isTrue);
      expect(user.login.password, isNot(other.encoded));
      expect(await Tokenize.verify('password123', encoded: user.login.password), isTrue);
    });

    test('happy path: authentication succeeds for registered user', () async {
      final auth = AuthModel();
      const login = Login(username: 'alice01', password: 'password123');

      final hashed = (await Tokenize.create('password123')).encoded;
      userRepo.users.add(User(id: 10, login: Login(username: 'alice01', password: hashed), firstname: 'alice01'));

      final user = await auth.authentication(login);

      expect(user, isNotNull);
      expect(user!.id, 10);
      expect(prefs.store['TOKEN_SECURE_KEY'], hashed);
      expect(secure.store['PASSWORD_SECURE_KEY'], hashed);
      expect(secure.store.containsKey(hashed), isTrue);
    });

    test('negative: authentication fails for unknown username/password', () async {
      final auth = AuthModel();
      const login = Login(username: 'ghost', password: 'password123');

      await expectLater(
        () => auth.authentication(login),
        throwsA(isA<CottonException>()),
      );
    });

    test('negative: authentication fails when password is wrong', () async {
      final auth = AuthModel();
      final wrong = Login(username: 'alice01', password: 'wrongpass');

      final hashed = (await Tokenize.create('password123')).encoded;
      userRepo.users.add(User(id: 10, login: Login(username: 'alice01', password: hashed), firstname: 'alice01'));

      await expectLater(() => auth.authentication(wrong), throwsA(isA<CottonException>()));
    });

    test('negative: authentication rolls back partial session on persist failure', () async {
      await locator.reset();
      userRepo = FakeUserRepository();
      final failingPrefs = _FailingSendPreferences();
      secure = FakeSecureStorage();
      locator.registerSingleton<UserRepository>(userRepo);
      locator.registerSingleton<Preferences>(failingPrefs);
      locator.registerSingleton<SecureStorage>(secure);

      final auth = AuthModel();
      const login = Login(username: 'alice01@example.com', password: 'password123');
      final hashed = (await Tokenize.create('password123')).encoded;
      final user = User(id: 10, login: Login(username: 'alice01', password: hashed), firstname: 'alice01');
      userRepo.users.add(user);

      await expectLater(() => auth.authentication(login), throwsA(isA<AuthException>()));

      // rollback should clear any partially written secure session keys
      expect(secure.store.containsKey('PASSWORD_SECURE_KEY'), isFalse);
      expect(secure.store.containsKey(hashed), isFalse);
      expect(failingPrefs.store.containsKey('TOKEN_SECURE_KEY'), isFalse);
    });

    test('migration: legacy-mid hash authenticates and upgrades to v2', () async {
      final auth = AuthModel();
      const login = Login(username: 'alice01', password: 'password123');
      final legacyMid = await Tokenize.generate('password123');
      userRepo.users.add(User(id: 11, login: Login(username: 'alice01', password: legacyMid), firstname: 'alice01'));

      final user = await auth.authentication(login);

      expect(user, isNotNull);
      expect(Tokenize.isV2(user!.login.password), isTrue);
      expect(user.login.password, isNot(legacyMid));
      expect(userRepo.users.first.login.password, user.login.password);
      expect(prefs.store['TOKEN_SECURE_KEY'], user.login.password);
      expect(secure.store['PASSWORD_SECURE_KEY'], user.login.password);
      expect(secure.store.containsKey(legacyMid), isFalse);
    });

    test('happy path: get() restores session when tokens match', () async {
      final auth = AuthModel();
      final hashed = (await Tokenize.create('password123')).encoded;
      final storedUser = User(id: 7, login: Login(username: 'alice01', password: hashed), firstname: 'alice01');
      userRepo.users.add(storedUser);

      prefs.store['TOKEN_SECURE_KEY'] = hashed;
      secure.store['PASSWORD_SECURE_KEY'] = hashed;
      secure.store[hashed] = jsonEncode(storedUser.toDbMap());

      final restored = await auth.get();
      expect(restored, isNotNull);
      expect(restored!.id, 7);
      expect(restored.login.username, 'alice01');
    });

    test('negative: get() returns null when no token in prefs', () async {
      final auth = AuthModel();
      final restored = await auth.get();
      expect(restored, isNull);
    });

    test('negative: get() returns null when token mismatches secure storage', () async {
      final auth = AuthModel();
      prefs.store['TOKEN_SECURE_KEY'] = 'token-a';
      secure.store['PASSWORD_SECURE_KEY'] = 'token-b';

      final restored = await auth.get();
      expect(restored, isNull);
    });

    test('happy path: deletation clears stored auth keys', () async {
      final auth = AuthModel();
      const passwordHash = r'v2$salt$hash';
      prefs.store['TOKEN_SECURE_KEY'] = passwordHash;
      secure.store['PASSWORD_SECURE_KEY'] = passwordHash;
      secure.store[passwordHash] = '{"id":1}';

      final result = await auth.deletation();
      expect(result, isTrue);
      expect(prefs.store.containsKey('TOKEN_SECURE_KEY'), isFalse);
      expect(secure.store.containsKey('PASSWORD_SECURE_KEY'), isFalse);
      expect(secure.store.containsKey(passwordHash), isFalse);
    });

    test('negative: deletation reports failure when secure storage throws', () async {
      await locator.reset();
      userRepo = FakeUserRepository();
      prefs = FakePreferences();
      secure = _ThrowingDeleteSecureStorage();
      locator.registerSingleton<UserRepository>(userRepo);
      locator.registerSingleton<Preferences>(prefs);
      locator.registerSingleton<SecureStorage>(secure);

      final auth = AuthModel();
      prefs.store['TOKEN_SECURE_KEY'] = 't';
      secure.store['PASSWORD_SECURE_KEY'] = 't';
      final result = await auth.deletation();
      expect(result, isFalse);
    });

    test('integration: register then authenticate then restore session', () async {
      final auth = AuthModel();
      const login = Login(username: 'bobuser@example.com', password: 'password123');

      final registered = await auth.registration(login);
      expect(registered.login.username, 'bobuser@example.com');

      // simulate repo having the registered user (repo.createUser was fire-and-forget)
      final hashed = registered.login.password;
      userRepo.users
        ..clear()
        ..add(User(id: 1, login: Login(username: 'bobuser@example.com', password: hashed), firstname: 'bobuser'));

      final authed = await auth.authentication(login);
      expect(authed, isNotNull);

      final restored = await auth.get();
      expect(restored, isNotNull);
      expect(restored!.login.username, 'bobuser@example.com');
    });
  });
}

