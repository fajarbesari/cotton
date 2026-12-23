import 'dart:convert';

import '../../../../core/exceptions/crypnote_exception.dart';
import '../../../../core/locator_service.dart';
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

      // Prefer secure-stored session payload; fall back to DB record.
      try {
        final userSecure = await _secureStorage.query(passwordHash);
        return UserDbX.fromDbMap(userSecure);
      } catch (_) {
        final users = await _userRepository.get();
        final match = users.where((e) => e.login.password == passwordHash);
        if (match.isEmpty) return null;
        return match.first;
      }
    } catch (_) {
      return null;
    }
  }

  Future<User?> authentication(Login login) async {
    final users = await _userRepository.get();
    if (users.isEmpty) {
      throw CrypnoteException('No registered users found');
    }

    final passwordHash = await Tokenize.generate(login.password);

    final matches = users.where(
      (e) => e.login.username == login.username && e.login.password == passwordHash,
    );

    if (matches.isEmpty) {
      throw CrypnoteException('Invalid username or password');
    }

    final user = matches.first;
    await _persistSession(user, passwordHash);
    return user;
  }

  Future<User> registration(Login login) async {
    final users = await _userRepository.get();

    final usernameExists = users.any((e) => e.login.username == login.username);
    if (usernameExists) {
      throw CrypnoteException('Username "${login.username}" is already taken');
    }

    final passwordHash = await Tokenize.generate(login.password);
    final hashedLogin = login.copyWith(password: passwordHash);

    final newUser = User(
      login: hashedLogin,
      firstname: login.username,
    );

    // Persist to DB first so we get a canonical record.
    final created = await _userRepository.createUser(newUser);

    // Store session payload keyed by password hash for restore.
    await _secureStorage.save(passwordHash, jsonEncode(created.toDbMap()));
    await _secureStorage.save(_passwordSecureKey, passwordHash);

    return created;
  }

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
    final savedUser = await _secureStorage.save(
      passwordHash,
      jsonEncode(user.toDbMap()),
    );
    final savedPasswordKey = await _secureStorage.save(_passwordSecureKey, passwordHash);
    final savedToken = await _prefs.send(_tokenSecureKey, passwordHash);

    if (!savedUser || !savedPasswordKey || !savedToken) {
      throw CrypnoteException('Failed to persist authentication session');
    }
  }
}
