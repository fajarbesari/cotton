import 'dart:convert';

import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  SecureStorage({FlutterSecureStorage? storage})
    : _flutterSecureStorage = storage ?? locator<FlutterSecureStorage>();

  final FlutterSecureStorage _flutterSecureStorage;

  // save value with username key
  Future<bool> save(String key, String value) async {
    try {
      await _flutterSecureStorage.write(key: key, value: value);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<String?> read(String key) async {
    try {
      return await _flutterSecureStorage.read(key: key);
    } catch (e) {
      rethrow;
    }
  }

  /// Reads a stored user payload by the password hash key.
  /// Returns the decoded user map previously saved during registration/login bootstrap.
  Future<Map<String, dynamic>> query(String passwordHash) async {
    final userSecure = await _flutterSecureStorage.read(key: passwordHash);

    if (userSecure == null || userSecure.isEmpty) {
      throw StorageException('Could not find stored session for key', null, 'storage.session_not_found');
    }

    final decoded = jsonDecode(userSecure);
    if (decoded is! Map<String, dynamic>) {
      throw StorageException('Stored session payload is invalid', null, 'storage.invalid_session_payload');
    }

    return decoded;
  }

  Future<bool> delete(String key) async {
    try {
      await _flutterSecureStorage.delete(key: key);
      return true;
    } catch (e) {
      rethrow;
    }
  }

  static String generateKeyFromValue(String value) => '$value${value.length}';
}
