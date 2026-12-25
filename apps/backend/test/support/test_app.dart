import 'dart:convert';

import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/http.dart';
import 'package:cotton_backend/src/metrics.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:cotton_backend/src/middleware/request_log.dart';
import 'package:cotton_backend/src/routes/auth_routes.dart';
import 'package:cotton_backend/src/routes/encryptbox_routes.dart';
import 'package:cotton_backend/src/routes/health_routes.dart';
import 'package:cotton_backend/src/routes/keys_routes.dart';
import 'package:cotton_backend/src/routes/sync_routes.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class TestApp {
  TestApp(this.db, this.handler, this.metrics);

  final AppDb db;
  final Handler handler;
  final AppMetrics? metrics;

  static TestApp create({
    int? maxBodyBytes,
    RateLimiter? rateLimiter,
    AppMetrics? metrics,
    String? metricsToken,
  }) {
    final db = AppDb.open(':memory:');
    final handler = _buildHandler(
      db,
      maxBodyBytes: maxBodyBytes,
      rateLimiter: rateLimiter,
      metrics: metrics,
      metricsToken: metricsToken,
    );
    return TestApp(db, handler, metrics);
  }

  static Handler _buildHandler(
    AppDb db, {
    int? maxBodyBytes,
    RateLimiter? rateLimiter,
    AppMetrics? metrics,
    String? metricsToken,
  }) {
    final router = Router(
      notFoundHandler: (Request request) =>
          jsonResponse({'error': 'Not found'}, statusCode: 404),
    );

    registerHealthRoutes(router, db: db);
    if (metrics != null) {
      registerMetricsRoutes(router,
          metrics: metrics, metricsToken: metricsToken);
    }
    registerAuthRoutes(router, db);

    final protected = Router(
      notFoundHandler: (Request request) =>
          jsonResponse({'error': 'Not found'}, statusCode: 404),
    );
    registerEncryptBoxRoutes(protected, db);
    registerAuthSessionRoutes(protected, db);
    registerSyncRoutes(protected, db);
    registerKeyRoutes(protected, db);

    router.mount('/api/',
        Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));
    router.mount('/v1/',
        Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));

    Future<Response> rootHandler(Request request) async {
      try {
        return await router.call(request);
      } on PayloadTooLargeException {
        return payloadTooLarge();
      } on FormatException catch (e) {
        return badRequest(e.message);
      }
    }

    var pipeline = const Pipeline();
    if (maxBodyBytes != null) {
      pipeline =
          pipeline.addMiddleware(bodyLimitMiddleware(maxBytes: maxBodyBytes));
    }
    if (metrics != null) {
      pipeline = pipeline.addMiddleware(metricsMiddleware(metrics));
    }
    if (rateLimiter != null) {
      pipeline = pipeline.addMiddleware(rateLimiter.middleware());
    }
    return pipeline.addHandler(rootHandler);
  }

  Future<Response> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    Map<String, String>? headers,
  }) async {
    final h = <String, String>{
      if (body != null) 'content-type': 'application/json',
      if (bearerToken != null) 'authorization': 'Bearer $bearerToken',
      ...?headers,
    };
    final req = Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: h,
      body: body == null ? null : jsonEncode(body),
    );
    return handler(req);
  }

  Future<Map<String, dynamic>> requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    Map<String, String>? headers,
  }) async {
    final res = await request(method, path,
        body: body, bearerToken: bearerToken, headers: headers);
    final text = await res.readAsString();
    final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    return {
      'status': res.statusCode,
      'body': decoded,
      'headers': res.headers,
    };
  }

  /// Sends a raw string body (for oversized/invalid JSON tests).
  Future<Map<String, dynamic>> requestRaw(
    String method,
    String path, {
    String? rawBody,
    String? bearerToken,
    Map<String, String>? headers,
  }) async {
    final h = <String, String>{
      if (rawBody != null) 'content-type': 'application/json',
      if (bearerToken != null) 'authorization': 'Bearer $bearerToken',
      ...?headers,
    };
    final req = Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: h,
      body: rawBody,
    );
    final res = await handler(req);
    final text = await res.readAsString();
    final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    return {
      'status': res.statusCode,
      'body': decoded,
      'headers': res.headers,
    };
  }

  void close() => db.close();
}
