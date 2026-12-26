import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/admin/admin_auth.dart';
import 'package:cotton_backend/src/admin/secret_cipher.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/email_verification.dart';
import 'package:cotton_backend/src/http.dart';
import 'package:cotton_backend/src/mailer.dart';
import 'package:cotton_backend/src/metrics.dart';
import 'package:cotton_backend/src/middleware/cors.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:cotton_backend/src/middleware/request_id.dart';
import 'package:cotton_backend/src/middleware/request_log.dart';
import 'package:cotton_backend/src/middleware/security_headers.dart';
import 'package:cotton_backend/src/routes/admin_routes.dart';
import 'package:cotton_backend/src/routes/auth_routes.dart';
import 'package:cotton_backend/src/routes/encryptbox_routes.dart';
import 'package:cotton_backend/src/routes/health_routes.dart';
import 'package:cotton_backend/src/routes/keys_routes.dart';
import 'package:cotton_backend/src/routes/sync_routes.dart';

Future<void> main(List<String> args) async {
  final dotEnv = loadDotEnv();
  final config = AppConfig.fromEnv(dotEnv);
  final logger = const JsonLogger();
  final metrics = AppMetrics();
  final adminSecretCipher = MaybeAdminSecretCipher(
    config.adminMfaEncryptionKey == null
        ? null
        : AdminSecretCipher(
            config.adminMfaEncryptionKey!,
            fallbackKeys: config.adminMfaEncryptionPreviousKeys,
          ),
  );
  final db = AppDb.open(config.dbPath, adminSecretCipher);

  // Admin bootstrap (first owner only). Never log passwords/secrets.
  if (config.adminConsoleEnabled) {
    final bootstrapUser = config.adminBootstrapUsername?.trim().toLowerCase();
    final bootstrapPass = config.adminBootstrapPassword;
    if (bootstrapUser != null && bootstrapPass != null && db.countAdminUsers() == 0) {
      db.createAdminUser(
        id: randomHex(16),
        username: bootstrapUser,
        passwordHash: hashAdminPassword(bootstrapPass),
        role: 'owner',
      );
      stdout.writeln('admin bootstrap owner created');
    }
  }

  final router = Router(
    notFoundHandler: (Request request) =>
        jsonResponse({'error': 'Not found'}, statusCode: 404),
  )..get(
      '/',
      (Request request) => jsonResponse({
            'service': 'cotton-backend',
            'status': 'ok',
            'docs':
                '/health, /ready, /metrics, /api/auth/*, /api/encryptboxes, /v1/sync/*',
          }));

  registerHealthRoutes(router, db: db);
  registerMetricsRoutes(router,
      metrics: metrics, metricsToken: config.metricsToken);

  final Mailer? mailer = config.resendApiKey != null
      ? ResendMailer(
          apiKey: config.resendApiKey!,
          from: config.emailFrom!,
          onAccepted: (id) =>
              logger.info('verification_email_accepted', {'resend_id': id}),
        )
      : config.emailLogCodes
          ? LogMailer(stdout.writeln)
          : null;
  registerAuthRoutes(
    router,
    db,
    verification: mailer == null
        ? null
        : EmailVerification(
            db,
            mailer,
            onSendFailure: (reason) => logger
                .error('verification_email_failed', {'reason': reason}),
          ),
  );

  // Protected API (requires Bearer access token).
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
  // v1 sync alias (also protected).
  router.mount('/v1/',
      Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));

  // Admin console (separate auth/RBAC). Mounted only when explicitly enabled.
  if (config.adminConsoleEnabled) {
    final adminRouter = Router(
      notFoundHandler: (Request request) =>
          jsonResponse({'error': 'Not found'}, statusCode: 404),
    );
    registerAdminRoutes(adminRouter, db, config);
    router.mount('/admin/v1', adminRouter.call);
  }

  Future<Response> handler(Request request) async {
    try {
      var future = router.call(request);
      if (config.requestTimeoutSeconds > 0) {
        future =
            future.timeout(Duration(seconds: config.requestTimeoutSeconds));
      }
      return await future;
    } on TimeoutException {
      metrics.requestTimeouts++;
      return jsonResponse(
        {'error': 'Request timeout', 'code': 'request_timeout'},
        statusCode: 504,
      );
    } on HijackException {
      rethrow;
    } on PayloadTooLargeException {
      return payloadTooLarge();
    } on FormatException catch (e) {
      return badRequest(e.message);
    } catch (e, stack) {
      // Do not log request bodies/tokens/ciphertext; log type + stack only.
      final requestId = request.context['cotton.requestId'];
      if (config.logFormat == 'json') {
        logger.error('unhandled_error', {
          'request_id': requestId,
          'method': request.method,
          'path': '/${request.url.path}',
          'error_type': e.runtimeType.toString(),
        });
        stderr.writeln('$stack');
      } else {
        stderr.writeln('Unhandled error: $e');
        stderr.writeln('$stack');
      }
      return jsonResponse(
        {'error': 'Internal server error', 'code': 'internal_error'},
        statusCode: 500,
      );
    }
  }

  RateLimitStore rateLimitStore;
  if (config.rateLimitStore == 'redis') {
    final redisUrl = config.redisUrl!;
    rateLimitStore = await RedisRateLimitStore.connect(redisUrl);
    stdout.writeln('Rate limit store: redis (${Uri.parse(redisUrl).host})');
  } else {
    rateLimitStore = InMemoryRateLimitStore();
    stdout.writeln('Rate limit store: memory (single-process only)');
  }

  final rateLimiter = RateLimiter(
    defaultPolicy: RateBucketPolicy(
      maxRequests: config.defaultRateLimit.maxRequests,
      window: config.defaultRateLimit.window,
    ),
    authPolicy: RateBucketPolicy(
      maxRequests: config.authRateLimit.maxRequests,
      window: config.authRateLimit.window,
    ),
    dataPolicy: RateBucketPolicy(
      maxRequests: config.syncRateLimit.maxRequests,
      window: config.syncRateLimit.window,
    ),
    adminAuthPolicy: RateBucketPolicy(
      maxRequests: config.adminAuthRateLimit.maxRequests,
      window: config.adminAuthRateLimit.window,
    ),
    adminMfaPolicy: RateBucketPolicy(
      maxRequests: config.adminMfaRateLimit.maxRequests,
      window: config.adminMfaRateLimit.window,
    ),
    adminPolicy: RateBucketPolicy(
      maxRequests: config.adminRateLimit.maxRequests,
      window: config.adminRateLimit.window,
    ),
    emailPolicy: mailer == null
        ? null
        : RateBucketPolicy(
            maxRequests: config.emailRateLimit.maxRequests,
            window: config.emailRateLimit.window,
          ),
    trustProxy: config.trustProxy,
    store: rateLimitStore,
    keyPrefix: config.rateLimitKeyPrefix,
    failOpenOnStoreError: config.rateLimitFailOpen,
    onStoreError: (e) {
      metrics.rateLimitStoreErrors++;
      logger.warn('rate_limit_store_error', {
        'error_type': e.runtimeType.toString(),
      });
    },
  );

  var pipeline = const Pipeline()
      .addMiddleware(requestIdMiddleware())
      .addMiddleware(securityHeadersMiddleware());

  if (config.logFormat == 'json') {
    pipeline = pipeline.addMiddleware(jsonRequestLogMiddleware(logger));
  } else {
    // Shelf default logger (method/path/status). No bodies/tokens logged.
    pipeline = pipeline.addMiddleware(logRequests());
  }

  pipeline = pipeline
      .addMiddleware(metricsMiddleware(metrics))
      .addMiddleware(corsMiddleware(allowedOrigins: config.corsOrigins))
      .addMiddleware(bodyLimitMiddleware(maxBytes: config.bodyLimitBytes))
      .addMiddleware(rateLimiter.middleware());

  final server = await shelf_io.serve(
    pipeline.addHandler(handler),
    InternetAddress.anyIPv4,
    config.port,
  );
  server.autoCompress =
      false; // avoid leaking info via compression side-channels; small JSON anyway

  stdout.writeln(
    'cotton-backend listening on http://${server.address.host}:${server.port} env=${config.appEnv}',
  );

  var shuttingDown = false;
  Future<void> shutdown(String signal) async {
    if (shuttingDown) return;
    shuttingDown = true;
    stdout.writeln('Shutting down ($signal)...');
    try {
      await server.close(force: false).timeout(const Duration(seconds: 10));
    } catch (_) {}
    try {
      await rateLimiter.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      db.close();
    } catch (_) {}
    stdout.writeln('Shutdown complete.');
  }

  ProcessSignal.sigint.watch().listen((_) async {
    await shutdown('SIGINT');
    exit(0);
  });
  // Windows has no SIGTERM. Listening fails asynchronously there, so a
  // try/catch cannot guard it.
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen((_) async {
      await shutdown('SIGTERM');
      exit(0);
    });
  }
}
