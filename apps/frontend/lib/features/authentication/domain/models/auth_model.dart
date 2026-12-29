import 'dart:convert';

import '../../../../core/exceptions/cotton_exception.dart';
import '../../../../core/locator_service.dart';
import '../../../../core/utils/email.dart';
import '../../../../core/utils/tokenize.dart';
import '../../../../repositories/user_repository.dart';
import '../../../../services/preferences.dart';
import '../../../../services/secure_storage.dart';
import '../entities/login.dart';
import '../entities/user.dart';

class AuthModel {
  static const String _passwordSecureKey = 'PASSWORD_SECURE_KEY';
  static const String _tokenSecureKey = 'TOKEN_SECURE_KEY';

  final UserRepository _userRepository = locator<UserRepository>();
  final Preferences _prefs = locator<Preferences>();
  final SecureStorage _secureStorage = locator<SecureStorage>();

  Future<User?> get() async {
    try {
      final token = await _prefs.get(_tokenSecureKey);
      if (token == null || token.isEmpty) return null;

      final passwordHash = await _secureStorage.read(_passwordSecureKey);
      if (passwordHash == null || passwordHash.isEmpty) return null;
      if (token != passwordHash) return null;

      // Prefer DB as source of truth; refresh secure payload when possible.
      final users = await _userRepository.get();
      final matches = users.where((e) => e.login.password == passwordHash).toList();
      if (matches.isNotEmpty) {
        final user = matches.first;
        await _secureStorage.save(passwordHash, jsonEncode(user.toDbMap()));
        return user;
      }

      // Fallback to secure-stored session payload.
      final userSecure = await _secureStorage.query(passwordHash);
      return UserDbX.fromDbMap(userSecure);
    } catch (_) {
      return null;
    }
  }

  /// Whether the session this browser tab uses was ended, or replaced by another
  /// account, in another tab. The token is kept in memory by each tab, while
  /// secure storage is read again. A failed read does not count.
  Future<bool> endedInAnotherTab() async {
    try {
      final token = await _prefs.get(_tokenSecureKey);
      if (token == null || token.isEmpty) return false;
      return await _secureStorage.read(_passwordSecureKey) != token;
    } catch (_) {
      return false;
    }
  }

  Future<User?> authentication(Login login) async {
    final username = login.username.trim();
    final password = login.password;

    final users = await _userRepository.get();
    if (users.isEmpty) {
      throw AuthException('No registered users found', null, 'auth.no_users');
    }

    final usernameMatches = users
        .where((e) => e.login.username.toLowerCase() == username.toLowerCase())
        .toList();
    if (usernameMatches.isEmpty) {
      throw AuthException('Invalid username or password', null, 'auth.invalid_credentials');
    }

    for (final user in usernameMatches) {
      final storedHash = user.login.password;
      final normalizedLogin = login.copyWith(username: username, password: password);
      final legacyPayloads = <String>[
        jsonEncode(normalizedLogin.toJson()),
        jsonEncode(normalizedLogin.toDbMap()),
        jsonEncode({'id': normalizedLogin.id, 'username': username, 'password': password}),
      ];
      final ok = await Tokenize.verify(
        password,
        encoded: storedHash,
        legacyPayloads: legacyPayloads,
      );
      if (!ok) continue;

      var authenticatedUser = user;

      // Migrate legacy hashes to v2 (random salt) on successful login.
      if (!Tokenize.isV2(storedHash)) {
        final upgraded = await Tokenize.create(password);
        authenticatedUser = user.copyWith(
          login: user.login.copyWith(password: upgraded.encoded),
        );
        authenticatedUser = await _userRepository.updateUser(authenticatedUser);
        await _cleanupLegacySessionKey(storedHash);
      }

      await _persistSession(authenticatedUser, authenticatedUser.login.password);
      return authenticatedUser;
    }

    throw AuthException('Invalid username or password', null, 'auth.invalid_credentials');
  }

  /// Whether [username] already has an account on this device. Case is ignored,
  /// as it is on the backend.
  Future<bool> existsLocally(String username) async {
    final wanted = username.trim().toLowerCase();
    final users = await _userRepository.get();
    return users.any((e) => e.login.username.toLowerCase() == wanted);
  }

  /// Creates this device's copy of an account and signs it in.
  ///
  /// Only call this after the backend has accepted the credentials.
  Future<User> adoptVerified(Login login) async {
    final username = normalizeEmail(login.username) ?? login.username.trim();
    final passwordHash = await Tokenize.create(login.password);
    final user = await _userRepository.createUser(
      User(
        login: login.copyWith(username: username, password: passwordHash.encoded),
        firstname: displayName(username),
      ),
    );
    await _persistSession(user, user.login.password);
    return user;
  }

  /// Checks a registration before anything is created, here or on the backend.
  /// Returns [login] with the email in its stored form.
  Future<Login> checkRegistration(Login login) async {
    final email = normalizeEmail(login.username);
    if (email == null) {
      throw AuthException('Email is not valid', null, 'auth.email_invalid');
    }
    if (login.password.length < 8) {
      throw AuthException('Password is too short', null, 'auth.password_too_short');
    }
    if (await existsLocally(email)) {
      throw AuthException('Email is already registered', null, 'auth.email_taken');
    }
    return login.copyWith(username: email);
  }

  Future<User> registration(Login login) async {
    final checked = await checkRegistration(login);
    final passwordHash = await Tokenize.create(checked.password);
    return _userRepository.createUser(
      User(
        login: checked.copyWith(password: passwordHash.encoded),
        firstname: displayName(checked.username),
      ),
    );
  }

  /// The part of an email before the @, or the whole username.
  static String displayName(String username) => username.split('@').first;

  Future<bool> deletation() async {
    try {
      final passwordHash = await _secureStorage.read(_passwordSecureKey);

      final results = await Future.wait<bool>([
        _prefs.delete(_tokenSecureKey),
        _secureStorage.delete(_passwordSecureKey),
        if (passwordHash != null && passwordHash.isNotEmpty)
          _secureStorage.delete(passwordHash)
        else
          Future.value(true),
      ]);

      return results.every((e) => e);
    } catch (_) {
      return false;
    }
  }

  Future<void> _persistSession(User user, String passwordHash) async {
    var savedUser = false;
    var savedPasswordKey = false;
    var savedToken = false;

    try {
      savedUser = await _secureStorage.save(passwordHash, jsonEncode(user.toDbMap()));
      savedPasswordKey = await _secureStorage.save(_passwordSecureKey, passwordHash);
      savedToken = await _prefs.send(_tokenSecureKey, passwordHash);

      if (!savedUser || !savedPasswordKey || !savedToken) {
        throw AuthException('Failed to persist authentication session', null, 'auth.session_persist_failed');
      }
    } catch (e) {
      // Best-effort rollback to avoid partial session state.
      try { await _prefs.delete(_tokenSecureKey); } catch (_) {}
      try { await _secureStorage.delete(_passwordSecureKey); } catch (_) {}
      try { await _secureStorage.delete(passwordHash); } catch (_) {}
      if (e is AuthException) rethrow;
      throw AuthException('Failed to persist authentication session', e, 'auth.session_persist_failed');
    }
  }

  Future<void> _cleanupLegacySessionKey(String legacyHash) async {
    try {
      await _secureStorage.delete(legacyHash);
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}


