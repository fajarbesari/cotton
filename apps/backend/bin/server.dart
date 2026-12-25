import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/http.dart';
import 'package:cotton_backend/src/middleware/cors.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:cotton_backend/src/routes/auth_routes.dart';
import 'package:cotton_backend/src/routes/encryptbox_routes.dart';
import 'package:cotton_backend/src/routes/health_routes.dart';
import 'package:cotton_backend/src/routes/sync_routes.dart';

Future<void> main(List<String> args) async {
  final dotEnv = loadDotEnv();
  final config = AppConfig.fromEnv(dotEnv);
  final db = AppDb.open(config.dbPath);

  final router = Router(
    notFoundHandler: (Request request) =>
        jsonResponse({'error': 'Not found'}, statusCode: 404),
  )..get('/', (Request request) => jsonResponse({
        'service': 'cotton-backend',
        'status': 'ok',
        'docs': '/health, /api/auth/*, /api/encryptboxes, /v1/sync/*',
      }));

  registerHealthRoutes(router);
  registerAuthRoutes(router, db);

  // Protected API (requires Bearer access token).
  final protected = Router(
    notFoundHandler: (Request request) =>
        jsonResponse({'error': 'Not found'}, statusCode: 404),
  );
  registerEncryptBoxRoutes(protected, db);
  registerAuthSessionRoutes(protected, db);
  registerSyncRoutes(protected, db);
  router.mount('/api/',
      Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));
  // v1 sync alias (also protected).
  router.mount('/v1/',
      Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));

  Future<Response> handler(Request request) async {
    try {
      return await router.call(request);
    } on HijackException {
      rethrow;
    } on FormatException catch (e) {
      return badRequest(e.message);
    } catch (e, stack) {
      stderr.writeln('Unhandled error: $e');
      stderr.writeln('$stack');
      return jsonResponse({'error': 'Internal server error'}, statusCode: 500);
    }
  }

  final rateLimiter = RateLimiter(
    maxRequests: config.rateLimitMaxRequests,
    window: Duration(seconds: config.rateLimitWindowSeconds),
  );

  final pipeline = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(rateLimiter.middleware())
      .addMiddleware(corsMiddleware(origin: config.corsOrigin))
      .addHandler(handler);

  final server = await shelf_io.serve(
    pipeline,
    InternetAddress.anyIPv4,
    config.port,
  );

  stdout.writeln(
    'cotton-backend listening on http://${server.address.host}:${server.port}',
  );

  ProcessSignal.sigint.watch().listen((_) async {
    db.close();
    await server.close();
  });
}
