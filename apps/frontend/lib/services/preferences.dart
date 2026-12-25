import '../core/exceptions/cotton_exception.dart';
import '../core/locator_service.dart';
import 'hive_box_service.dart';

class Preferences {
  final HiveBoxService _hiveBoxService = locator<HiveBoxService>();

  Future<bool> send(String key, String value) async {
    try {
      return await _hiveBoxService.insert(key, value);
    } catch (e) {
      throw cottonException('Failed to save preference "$key"', e);
    }
  }

  Future<bool> delete(String key) async {
    try {
      return await _hiveBoxService.delete(key);
    } catch (e) {
      throw cottonException('Failed to delete preference "$key"', e);
    }
  }

  Future<String?> get(String key) async {
    try {
      return await _hiveBoxService.read(key);
    } catch (_) {
      return null;
    }
  }
}
