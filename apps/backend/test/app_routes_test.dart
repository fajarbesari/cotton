import 'package:cotton_backend/src/config.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  Future<Map<String, dynamic>> latest(Map<String, String> env) async {
    final app = TestApp.create(config: AppConfig.fromEnv(env));
    addTearDown(app.close);
    return app.requestJson('GET', '/api/app/android/latest');
  }

  test('tells anyone which Android app is the latest', () async {
    final res = await latest(
      {'ANDROID_APP_VERSION': '1.2.0', 'ANDROID_APP_BUILD': '57'},
    );
    expect(res['status'], 200);
    expect(res['body'], {
      'version': '1.2.0',
      'build': 57,
      'url': '/downloads/cotton.apk?v=57',
    });
  });

  test('has nothing to offer when the image was built without one', () async {
    for (final env in [
      <String, String>{},
      {'ANDROID_APP_VERSION': '', 'ANDROID_APP_BUILD': ''},
      {'ANDROID_APP_VERSION': '1.2.0'},
    ]) {
      final res = await latest(env);
      expect(res['status'], 404);
      expect((res['body'] as Map)['code'], 'no_release');
    }
  });

  test('a build that is no number stops the server', () {
    expect(
      () => AppConfig.fromEnv(
        {'ANDROID_APP_VERSION': '1.2.0', 'ANDROID_APP_BUILD': 'x'},
      ),
      throwsFormatException,
    );
  });
}
