import 'package:hive_flutter/hive_flutter.dart';

class HiveBoxService {
  static const String _appConfigBoxName = 'App_Config_Box';

  Future<Box<String>> get _box async => Hive.openBox<String>(_appConfigBoxName);

  Future<String?> read(String key) async {
    try {
      final box = await _box;
      return box.get(key);
    } catch (_) {
      return null;
    }
  }

  Future<bool> insert(String key, String value) async {
    try {
      final box = await _box;
      await box.put(key, value);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(String key) async {
    try {
      final box = await _box;
      await box.delete(key);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Rewrites the file, so deleted values no longer remain in it.
  Future<void> compact() async => (await _box).compact();
}
