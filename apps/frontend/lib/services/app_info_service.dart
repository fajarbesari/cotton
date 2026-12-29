import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks Android about the installed app.
class AppInfoService {
  const AppInfoService();

  static const _channel = MethodChannel('cotton/app');

  /// The installed version, or null where the app is not installed as an APK.
  /// [build] rises with every release.
  Future<({String name, int build})?> version() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final info = await _channel.invokeMapMethod<String, Object?>('version');
    return (name: info!['name'] as String? ?? '', build: info['build'] as int);
  }

  /// Opens [url] in the browser. Returns whether that worked.
  Future<bool> open(Uri url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', '$url') ?? false;
    } on PlatformException {
      return false;
    }
  }
}
