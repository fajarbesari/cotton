import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/secure_storage.dart';

class FakeSecureStorage implements SecureStorage {
  final store = <String, String>{};

  /// What the platform does wrong.
  bool failReads = false;
  bool failSaves = false;
  bool loseSaves = false;

  @override
  Future<bool> save(String key, String value) async {
    if (failSaves) return false;
    if (!loseSaves) store[key] = value;
    return true;
  }

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('storage is locked');
    return store[key];
  }

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<Map<String, dynamic>> query(String passwordHash) =>
      throw UnimplementedError();
}

class FakePreferences implements Preferences {
  final store = <String, String>{};

  @override
  Future<bool> send(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<String?> get(String key) async => store[key];
}
