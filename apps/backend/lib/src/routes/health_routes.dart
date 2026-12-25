import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../db.dart';
import '../http.dart';
import '../metrics.dart';

void registerHealthRoutes(Router router, {AppDb? db}) {
  Response healthHandler(Request request) {
    return jsonResponse({
      'status': 'ok',
      'service': 'cotton-backend',
    });
  }

  Response readyHandler(Request request) {
    final ready = db?.isReady() ?? false;
    if (ready) {
      return jsonResponse({
        'status': 'ready',
        'service': 'cotton-backend',
        'db': 'ok',
      });
    }
    return jsonResponse(
      {
        'status': 'not_ready',
        'service': 'cotton-backend',
        'db': 'unavailable',
      },
      statusCode: 503,
    );
  }

  router.get('/health', healthHandler);
  router.get('/health/', healthHandler);
  router.get('/ready', readyHandler);
  router.get('/ready/', readyHandler);
}

void registerMetricsRoutes(
  Router router, {
  required AppMetrics metrics,
  String? metricsToken,
}) {
  router.get('/metrics', (Request request) async {
    if (metricsToken != null && metricsToken.isNotEmpty) {
      final auth = request.headers['authorization'] ?? '';
      if (auth != 'Bearer $metricsToken') {
        return jsonResponse({'error': 'Unauthorized'}, statusCode: 401);
      }
    }
    return jsonResponse({
      'status': 'ok',
      'service': 'cotton-backend',
      'metrics': metrics.toJson(),
    });
  });
}
