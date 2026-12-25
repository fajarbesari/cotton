import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http.dart';

void registerHealthRoutes(Router router) {
  Response handler(Request request) {
    return jsonResponse({
      'status': 'ok',
      'service': 'cotton-backend',
    });
  }

  router.get('/health', handler);
  router.get('/health/', handler);
}
