import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http.dart';

/// What the apps may ask about themselves. Public: it says nothing about users.
void registerAppRoutes(
  Router router, {
  ({String version, int build})? androidApp,
}) {
  router.get('/api/app/android/latest', (Request request) {
    if (androidApp == null) {
      return jsonResponse(
        {'error': 'No Android app to download', 'code': 'no_release'},
        statusCode: 404,
      );
    }
    return jsonResponse({
      'version': androidApp.version,
      'build': androidApp.build,
      // The build makes the address new, so that no cache returns an older file.
      'url': '/downloads/cotton.apk?v=${androidApp.build}',
    });
  });
}
