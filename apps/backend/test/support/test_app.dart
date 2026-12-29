import 'dart:convert';
import 'dart:typed_data';

import 'package:cotton_backend/src/admin/secret_cipher.dart';
import 'package:cotton_backend/src/auth.dart';
import 'package:cotton_backend/src/config.dart';
import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/email_verification.dart';
import 'package:cotton_backend/src/http.dart';
import 'package:cotton_backend/src/mailer.dart';
import 'package:cotton_backend/src/metrics.dart';
import 'package:cotton_backend/src/middleware/rate_limit.dart';
import 'package:cotton_backend/src/middleware/request_log.dart';
import 'package:cotton_backend/src/routes/admin_routes.dart';
import 'package:cotton_backend/src/routes/app_routes.dart';
import 'package:cotton_backend/src/routes/auth_routes.dart';
import 'package:cotton_backend/src/routes/encryptbox_routes.dart';
import 'package:cotton_backend/src/routes/health_routes.dart';
import 'package:cotton_backend/src/routes/keys_routes.dart';
import 'package:cotton_backend/src/routes/settings_routes.dart';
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
    bool adminConsoleEnabled = false,
    bool adminMfaRequired = false,
    String adminMfaIssuer = 'Cotton Admin',
    String? adminMfaEncryptionKey,
    List<String> adminMfaEncryptionPreviousKeys = const [],
    int adminMfaMaxAttempts = 5,
    int adminMfaLockMinutes = 15,
    bool adminPasskeysEnabled = false,
    String adminPasskeyRpId = 'localhost',
    String adminPasskeyRpName = 'Cotton Admin',
    List<String> adminPasskeyOrigins = const ['http://localhost:5174'],
    int adminPasskeyChallengeTtlSeconds = 300,
    bool adminPasskeyPasswordlessEnabled = false,
    int adminAuditRetentionDays = 0,
    AppConfig? config,
    Mailer? mailer,
    DateTime Function()? now,
  }) {
    Uint8List? keyBytes;
    if (adminMfaEncryptionKey != null) {
      final raw = adminMfaEncryptionKey.trim();
      try {
        keyBytes = Uint8List.fromList(base64.decode(raw));
      } catch (_) {
        keyBytes = Uint8List.fromList(base64Url.decode(base64Url.normalize(raw)));
      }
    } else {
      keyBytes = config?.adminMfaEncryptionKey;
    }
    final fallbackKeys = <Uint8List>[
      ...adminMfaEncryptionPreviousKeys.map((raw) {
        try {
          return Uint8List.fromList(base64.decode(raw.trim()));
        } catch (_) {
          return Uint8List.fromList(base64Url.decode(base64Url.normalize(raw.trim())));
        }
      }),
      if (adminMfaEncryptionKey == null)
        ...(config?.adminMfaEncryptionPreviousKeys ?? const <Uint8List>[]),
    ];
    final cipher = MaybeAdminSecretCipher(
      keyBytes == null
          ? null
          : AdminSecretCipher(keyBytes, fallbackKeys: fallbackKeys),
    );
    final db = AppDb.open(':memory:', cipher);
    final handler = _buildHandler(
      db,
      maxBodyBytes: maxBodyBytes,
      rateLimiter: rateLimiter,
      metrics: metrics,
      metricsToken: metricsToken,
      adminConsoleEnabled: adminConsoleEnabled,
      adminMfaRequired: adminMfaRequired,
      adminMfaIssuer: adminMfaIssuer,
      adminMfaEncryptionKey: adminMfaEncryptionKey,
      adminMfaEncryptionPreviousKeys: adminMfaEncryptionPreviousKeys,
      adminMfaMaxAttempts: adminMfaMaxAttempts,
      adminMfaLockMinutes: adminMfaLockMinutes,
      adminPasskeysEnabled: adminPasskeysEnabled,
      adminPasskeyRpId: adminPasskeyRpId,
      adminPasskeyRpName: adminPasskeyRpName,
      adminPasskeyOrigins: adminPasskeyOrigins,
      adminPasskeyChallengeTtlSeconds: adminPasskeyChallengeTtlSeconds,
      adminPasskeyPasswordlessEnabled: adminPasskeyPasswordlessEnabled,
      adminAuditRetentionDays: adminAuditRetentionDays,
      config: config,
      mailer: mailer,
      now: now,
    );
    return TestApp(db, handler, metrics);
  }

  static Handler _buildHandler(
    AppDb db, {
    int? maxBodyBytes,
    RateLimiter? rateLimiter,
    AppMetrics? metrics,
    String? metricsToken,
    bool adminConsoleEnabled = false,
    bool adminMfaRequired = false,
    String adminMfaIssuer = 'Cotton Admin',
    String? adminMfaEncryptionKey,
    List<String> adminMfaEncryptionPreviousKeys = const [],
    int adminMfaMaxAttempts = 5,
    int adminMfaLockMinutes = 15,
    bool adminPasskeysEnabled = false,
    String adminPasskeyRpId = 'localhost',
    String adminPasskeyRpName = 'Cotton Admin',
    List<String> adminPasskeyOrigins = const ['http://localhost:5174'],
    int adminPasskeyChallengeTtlSeconds = 300,
    bool adminPasskeyPasswordlessEnabled = false,
    int adminAuditRetentionDays = 0,
    AppConfig? config,
    Mailer? mailer,
    DateTime Function()? now,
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
    registerAuthRoutes(router, db,
        verification:
            mailer == null ? null : EmailVerification(db, mailer, now: now));
    registerAppRoutes(router, androidApp: config?.androidApp);

    final protected = Router(
      notFoundHandler: (Request request) =>
          jsonResponse({'error': 'Not found'}, statusCode: 404),
    );
    registerEncryptBoxRoutes(protected, db);
    registerAuthSessionRoutes(protected, db);
    registerSyncRoutes(protected, db);
    registerKeyRoutes(protected, db);
    registerSettingsRoutes(protected, db);

    router.mount('/api/',
        Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));
    router.mount('/v1/',
        Pipeline().addMiddleware(requireAuth(db)).addHandler(protected.call));

    if (adminConsoleEnabled) {
      final cfg = config ??
          AppConfig.fromEnv({
            'ADMIN_CONSOLE_ENABLED': 'true',
            'ADMIN_BOOTSTRAP_USERNAME': 'owner',
            'ADMIN_BOOTSTRAP_PASSWORD': 'owner-password-123',
            'ADMIN_ACCESS_TOKEN_TTL_SECONDS': '900',
            'ADMIN_MFA_REQUIRED': adminMfaRequired ? 'true' : 'false',
            'ADMIN_MFA_ISSUER': adminMfaIssuer,
            'ADMIN_MFA_MAX_ATTEMPTS': '$adminMfaMaxAttempts',
            'ADMIN_MFA_LOCK_MINUTES': '$adminMfaLockMinutes',
            'ADMIN_PASSKEYS_ENABLED': adminPasskeysEnabled ? 'true' : 'false',
            'ADMIN_PASSKEY_PASSWORDLESS_ENABLED':
                adminPasskeyPasswordlessEnabled ? 'true' : 'false',
            'ADMIN_AUDIT_RETENTION_DAYS': '$adminAuditRetentionDays',
            if (adminPasskeysEnabled) 'ADMIN_RP_ID': adminPasskeyRpId,
            if (adminPasskeysEnabled) 'ADMIN_RP_NAME': adminPasskeyRpName,
            if (adminPasskeysEnabled)
              'ADMIN_ORIGINS': adminPasskeyOrigins.join(','),
            'ADMIN_PASSKEY_CHALLENGE_TTL_SECONDS':
                '$adminPasskeyChallengeTtlSeconds',
            if (adminMfaEncryptionKey != null)
              'ADMIN_MFA_ENCRYPTION_KEY': adminMfaEncryptionKey,
            if (adminMfaEncryptionPreviousKeys.isNotEmpty)
              'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS':
                  adminMfaEncryptionPreviousKeys.join(','),
          });
      final adminRouter = Router(
        notFoundHandler: (Request request) =>
            jsonResponse({'error': 'Not found'}, statusCode: 404),
      );
      registerAdminRoutes(adminRouter, db, cfg);
      router.mount('/admin/v1', adminRouter.call);
    }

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
