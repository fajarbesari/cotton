import 'dart:io';
import 'dart:typed_data';

import 'admin/secret_cipher.dart';

/// Minimal .env loader (KEY=VALUE, # comments). Does not override existing
/// Platform.environment values; process env always wins.
Map<String, String> loadDotEnv([String path = '.env']) {
  final file = File(path);
  final values = <String, String>{};
  if (!file.existsSync()) return values;
  for (final rawLine in file.readAsLinesSync()) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final idx = line.indexOf('=');
    if (idx <= 0) continue;
    final key = line.substring(0, idx).trim();
    var value = line.substring(idx + 1).trim();
    // Strip optional surrounding quotes.
    if ((value.startsWith('"') && value.endsWith('"')) ||
        (value.startsWith("'") && value.endsWith("'"))) {
      value = value.substring(1, value.length - 1);
    }
    values[key] = value;
  }
  return values;
}

class RateLimitPolicy {
  const RateLimitPolicy(
      {required this.maxRequests, required this.windowSeconds});

  final int maxRequests;
  final int windowSeconds;

  Duration get window => Duration(seconds: windowSeconds);
}

class AppConfig {
  final int port;
  final String corsOrigin;
  final List<String> corsOrigins;
  final String dbPath;
  final int bodyLimitBytes;
  final bool trustProxy;
  final RateLimitPolicy defaultRateLimit;
  final RateLimitPolicy authRateLimit;
  final RateLimitPolicy syncRateLimit;
  final String? databaseUrl; // reserved for future non-sqlite backends
  final String appEnv;
  // Image tag the container was started from, shown in the admin console.
  final String? version;
  // The Android app that belongs to this server, set by CD in the image. Null
  // when there is none to offer.
  final ({String version, int build})? androidApp;
  final String logFormat; // 'text' | 'json'
  final String? metricsToken;
  final String rateLimitStore; // 'memory' | 'redis'
  final String? redisUrl;
  final String rateLimitKeyPrefix;
  final bool rateLimitFailOpen;
  final int requestTimeoutSeconds;
  // Admin console (disabled by default). Admin is a separate principal/surface.
  final bool adminConsoleEnabled;
  final String? adminBootstrapUsername;
  final String? adminBootstrapPassword;
  final int adminAccessTokenTtlSeconds;
  final RateLimitPolicy adminAuthRateLimit;
  final RateLimitPolicy adminMfaRateLimit;
  final RateLimitPolicy adminRateLimit;
  // Admin MFA hardening.
  final String adminMfaIssuer;
  final bool adminMfaRequired;
  // Base64-encoded 32-byte key for encrypting admin TOTP secrets at rest.
  // Source: ADMIN_MFA_ENCRYPTION_KEY (store in GitHub Secrets / deploy env).
  // This is the CURRENT key used for new encryption.
  final Uint8List? adminMfaEncryptionKey;
  // Optional previous key(s) accepted for decryption during key rotation.
  // Source: ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS (comma-separated base64 32-byte keys).
  final List<Uint8List> adminMfaEncryptionPreviousKeys;
  // Per-admin MFA attempt lockout (failed TOTP/recovery verification attempts).
  final int adminMfaMaxAttempts;
  final int adminMfaLockMinutes;

  // WebAuthn / passkeys (admin auth only). Disabled by default.
  final bool adminPasskeysEnabled;
  final String adminPasskeyRpId;
  final String adminPasskeyRpName;
  final List<String> adminPasskeyOrigins;
  final int adminPasskeyChallengeTtlSeconds;
  // Minimal passwordless passkey login (phase 2 preview). Disabled by default.
  // When false, password step-up remains required for passkey login.
  final bool adminPasskeyPasswordlessEnabled;

  // Audit retention. 0 disables pruning (default).
  final int adminAuditRetentionDays;

  // Email verification for new accounts: on when Resend is configured, or when
  // codes are printed for local development.
  final String? resendApiKey;
  final String? emailFrom;
  final bool emailLogCodes;
  final RateLimitPolicy emailRateLimit;

  const AppConfig({
    required this.port,
    required this.corsOrigin,
    required this.corsOrigins,
    required this.dbPath,
    required this.bodyLimitBytes,
    required this.trustProxy,
    required this.defaultRateLimit,
    required this.authRateLimit,
    required this.syncRateLimit,
    required this.databaseUrl,
    required this.appEnv,
    this.version,
    this.androidApp,
    required this.logFormat,
    required this.metricsToken,
    required this.rateLimitStore,
    required this.redisUrl,
    required this.rateLimitKeyPrefix,
    required this.rateLimitFailOpen,
    required this.requestTimeoutSeconds,
    required this.adminConsoleEnabled,
    required this.adminBootstrapUsername,
    required this.adminBootstrapPassword,
    required this.adminAccessTokenTtlSeconds,
    required this.adminAuthRateLimit,
    required this.adminMfaRateLimit,
    required this.adminRateLimit,
    required this.adminMfaIssuer,
    required this.adminMfaRequired,
    required this.adminMfaEncryptionKey,
    this.adminMfaEncryptionPreviousKeys = const [],
    required this.adminMfaMaxAttempts,
    required this.adminMfaLockMinutes,
    required this.adminPasskeysEnabled,
    required this.adminPasskeyRpId,
    required this.adminPasskeyRpName,
    required this.adminPasskeyOrigins,
    required this.adminPasskeyChallengeTtlSeconds,
    required this.adminPasskeyPasswordlessEnabled,
    required this.adminAuditRetentionDays,
    this.resendApiKey,
    this.emailFrom,
    this.emailLogCodes = false,
    this.emailRateLimit =
        const RateLimitPolicy(maxRequests: 20, windowSeconds: 3600),
  });

  // Backward-compat getters used by existing code/tests if any.
  int get rateLimitMaxRequests => defaultRateLimit.maxRequests;
  int get rateLimitWindowSeconds => defaultRateLimit.windowSeconds;

  bool get allowAnyCorsOrigin =>
      corsOrigins.length == 1 && corsOrigins.first == '*';

  bool get isProduction {
    final v = appEnv.trim().toLowerCase();
    return v == 'production' || v == 'prod';
  }

  factory AppConfig.fromEnv(Map<String, String> dotEnv) {
    String read(String key, String fallback) =>
        Platform.environment[key] ?? dotEnv[key] ?? fallback;
    String? readOptional(String key) {
      final v = Platform.environment[key] ?? dotEnv[key];
      if (v == null || v.trim().isEmpty) return null;
      return v.trim();
    }

    int readInt(String key, String fallback, {int? min, int? max}) {
      final raw = read(key, fallback).trim();
      final value = int.tryParse(raw);
      if (value == null) {
        throw FormatException('Invalid $key: $raw');
      }
      if (min != null && value < min) {
        throw FormatException('Invalid $key: $raw (min $min)');
      }
      if (max != null && value > max) {
        throw FormatException('Invalid $key: $raw (max $max)');
      }
      return value;
    }

    bool readBool(String key, bool fallback) {
      final raw = readOptional(key);
      if (raw == null) return fallback;
      switch (raw.toLowerCase()) {
        case '1':
        case 'true':
        case 'yes':
        case 'on':
          return true;
        case '0':
        case 'false':
        case 'no':
        case 'off':
          return false;
        default:
          throw FormatException('Invalid $key: $raw (expected boolean)');
      }
    }

    final appEnv = read('APP_ENV', 'development').trim().toLowerCase();
    const allowedEnvs = {
      'development',
      'dev',
      'test',
      'staging',
      'production',
      'prod'
    };
    if (!allowedEnvs.contains(appEnv)) {
      throw FormatException('Invalid APP_ENV: $appEnv');
    }
    final isProd = appEnv == 'production' || appEnv == 'prod';

    final port = readInt('PORT', '3000', min: 1, max: 65535);

    final corsOrigin = read('CORS_ORIGIN', '*').trim();
    if (corsOrigin.isEmpty) {
      throw const FormatException('CORS_ORIGIN must not be empty');
    }
    final corsOrigins = corsOrigin
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (corsOrigins.isEmpty) {
      throw const FormatException('CORS_ORIGIN must not be empty');
    }
    if (corsOrigins.any((o) => o == '*') && corsOrigins.length != 1) {
      throw const FormatException(
          'CORS_ORIGIN cannot combine "*" with specific origins');
    }
    for (final origin in corsOrigins) {
      if (origin == '*') continue;
      final uri = Uri.tryParse(origin);
      final valid = uri != null &&
          uri.hasScheme &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty;
      if (!valid) {
        throw FormatException(
            'Invalid CORS_ORIGIN entry: $origin (use "*" or explicit http(s) origin)');
      }
    }
    if (isProd && corsOrigins.any((o) => o == '*')) {
      throw const FormatException(
          'CORS_ORIGIN must be an explicit allowlist in production (no "*")');
    }

    final dbPath = read('DB_PATH', 'cotton_backend.db').trim();
    if (dbPath.isEmpty) {
      throw const FormatException('DB_PATH must not be empty');
    }

    // Modest default: 256 KiB JSON body cap for this ciphertext-only API.
    final bodyLimitBytes =
        readInt('BODY_LIMIT_BYTES', '262144', min: 1024, max: 10 * 1024 * 1024);
    final trustProxy = readBool('TRUST_PROXY', false);

    final rlMax = readInt('RATE_LIMIT_MAX', '120', min: 1);
    final rlWin = readInt('RATE_LIMIT_WINDOW_SECONDS', '60', min: 1);
    final authMax = readInt('RATE_LIMIT_AUTH_MAX', '30', min: 1);
    final authWin = readInt('RATE_LIMIT_AUTH_WINDOW_SECONDS', '$rlWin', min: 1);
    final syncMax = readInt('RATE_LIMIT_SYNC_MAX', '$rlMax', min: 1);
    final syncWin = readInt('RATE_LIMIT_SYNC_WINDOW_SECONDS', '$rlWin', min: 1);

    final databaseUrl = readOptional('DATABASE_URL');
    if (databaseUrl != null &&
        !databaseUrl.startsWith('sqlite:') &&
        !databaseUrl.startsWith('postgres:') &&
        !databaseUrl.startsWith('postgresql:')) {
      // Keep permissive but catch obvious misconfig.
      stderr.writeln(
          'WARN: DATABASE_URL scheme not recognized; using DB_PATH/sqlite.');
    }

    final logFormat = read('LOG_FORMAT', 'text').trim().toLowerCase();
    if (logFormat != 'text' && logFormat != 'json') {
      throw FormatException(
          'Invalid LOG_FORMAT: $logFormat (expected text|json)');
    }

    final metricsToken = readOptional('METRICS_TOKEN');
    if (isProd && metricsToken == null) {
      // Do not hard-fail to avoid lockout, but make it explicit.
      stderr.writeln(
          'WARN: METRICS_TOKEN is not set; /metrics will be unauthenticated (safe counters only).');
    }

    final rateLimitStore =
        read('RATE_LIMIT_STORE', 'memory').trim().toLowerCase();
    if (rateLimitStore != 'memory' && rateLimitStore != 'redis') {
      throw FormatException(
          'Invalid RATE_LIMIT_STORE: $rateLimitStore (expected memory|redis)');
    }
    final redisUrl = readOptional('REDIS_URL');
    if (rateLimitStore == 'redis' && (redisUrl == null || redisUrl.isEmpty)) {
      throw const FormatException(
          'REDIS_URL is required when RATE_LIMIT_STORE=redis');
    }
    if (redisUrl != null) {
      final uri = Uri.tryParse(redisUrl);
      final ok = uri != null &&
          (uri.scheme == 'redis' || uri.scheme == 'rediss') &&
          uri.host.isNotEmpty;
      if (!ok) {
        throw const FormatException(
            'Invalid REDIS_URL (expected redis:// or rediss:// URL)');
      }
    }

    final rateLimitKeyPrefix =
        read('RATE_LIMIT_KEY_PREFIX', 'cotton:rl').trim();
    if (rateLimitKeyPrefix.isEmpty || rateLimitKeyPrefix.length > 128) {
      throw const FormatException('RATE_LIMIT_KEY_PREFIX must be 1..128 chars');
    }
    final rateLimitFailOpen = readBool('RATE_LIMIT_FAIL_OPEN', true);
    final requestTimeoutSeconds =
        readInt('REQUEST_TIMEOUT_SECONDS', '30', min: 0, max: 300);

    final adminConsoleEnabled = readBool('ADMIN_CONSOLE_ENABLED', false);
    final adminBootstrapUsername = readOptional('ADMIN_BOOTSTRAP_USERNAME');
    final adminBootstrapPassword = readOptional('ADMIN_BOOTSTRAP_PASSWORD');
    if (adminConsoleEnabled) {
      if ((adminBootstrapUsername == null) != (adminBootstrapPassword == null)) {
        throw const FormatException(
            'ADMIN_BOOTSTRAP_USERNAME and ADMIN_BOOTSTRAP_PASSWORD must be set together');
      }
      if (adminBootstrapUsername != null && adminBootstrapUsername.length < 3) {
        throw const FormatException(
            'ADMIN_BOOTSTRAP_USERNAME must be at least 3 chars');
      }
      if (adminBootstrapPassword != null &&
          adminBootstrapPassword.length < 12) {
        throw const FormatException(
            'ADMIN_BOOTSTRAP_PASSWORD must be at least 12 chars');
      }
    }

    final adminAccessTokenTtlSeconds =
        readInt('ADMIN_ACCESS_TOKEN_TTL_SECONDS', '900', min: 60, max: 3600);
    final adminAuthMax = readInt('ADMIN_RATE_LIMIT_AUTH_MAX', '10', min: 1);
    final adminAuthWin =
        readInt('ADMIN_RATE_LIMIT_AUTH_WINDOW_SECONDS', '60', min: 1);
    final adminMfaMax = readInt('ADMIN_RATE_LIMIT_MFA_MAX', '10', min: 1);
    final adminMfaWin =
        readInt('ADMIN_RATE_LIMIT_MFA_WINDOW_SECONDS', '60', min: 1);
    final adminMax = readInt('ADMIN_RATE_LIMIT_MAX', '60', min: 1);
    final adminWin = readInt('ADMIN_RATE_LIMIT_WINDOW_SECONDS', '60', min: 1);
    final adminMfaIssuer = read('ADMIN_MFA_ISSUER', 'Cotton Admin').trim();
    if (adminMfaIssuer.isEmpty || adminMfaIssuer.length > 64) {
      throw const FormatException('ADMIN_MFA_ISSUER must be 1..64 chars');
    }
    final adminMfaRequired = readBool('ADMIN_MFA_REQUIRED', false);
    final adminMfaMaxAttempts =
        readInt('ADMIN_MFA_MAX_ATTEMPTS', '5', min: 1, max: 100);
    final adminMfaLockMinutes =
        readInt('ADMIN_MFA_LOCK_MINUTES', '15', min: 1, max: 1440);

    final adminMfaEncryptionKeyRaw = readOptional('ADMIN_MFA_ENCRYPTION_KEY');
    Uint8List? adminMfaEncryptionKey;
    if (adminMfaEncryptionKeyRaw != null) {
      try {
        adminMfaEncryptionKey = AdminSecretCipher.parseKey(adminMfaEncryptionKeyRaw);
      } on FormatException catch (e) {
        // Preserve stable, actionable message.
        final msg = e.message;
        if (msg.startsWith('ADMIN_MFA_ENCRYPTION_KEY')) {
          throw FormatException(msg);
        }
        throw FormatException('ADMIN_MFA_ENCRYPTION_KEY is invalid: $msg');
      }
      if (adminMfaEncryptionKey == null) {
        // Should not happen since readOptional returned non-null/non-empty,
        // but treat as invalid.
        throw const FormatException('ADMIN_MFA_ENCRYPTION_KEY is invalid');
      }
    }

    final adminMfaEncryptionPreviousRaw =
        readOptional('ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS');
    final adminMfaEncryptionPreviousKeys = <Uint8List>[];
    if (adminMfaEncryptionPreviousRaw != null) {
      // Comma-separated list of base64 32-byte keys (or a single key).
      final parts = adminMfaEncryptionPreviousRaw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.isEmpty) {
        throw const FormatException(
            'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS must contain at least one key when set');
      }
      for (var i = 0; i < parts.length; i++) {
        try {
          final parsed = AdminSecretCipher.parseKey(parts[i]);
          if (parsed == null) {
            throw const FormatException('key is empty');
          }
          adminMfaEncryptionPreviousKeys.add(parsed);
        } on FormatException catch (e) {
          throw FormatException(
              'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS entry ${i + 1} is invalid: ${e.message}');
        }
      }
    }

    if (adminMfaEncryptionPreviousKeys.isNotEmpty &&
        adminMfaEncryptionKey == null) {
      throw const FormatException(
          'ADMIN_MFA_ENCRYPTION_KEY is required when ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS is set');
    }

    if (isProd && adminConsoleEnabled) {
      if (!adminMfaRequired) {
        throw const FormatException(
            'ADMIN_MFA_REQUIRED must be true when ADMIN_CONSOLE_ENABLED=true in production');
      }
      if (adminMfaEncryptionKey == null) {
        throw const FormatException(
            'ADMIN_MFA_ENCRYPTION_KEY is required when ADMIN_CONSOLE_ENABLED=true in production');
      }
    }

    final adminPasskeysEnabled = readBool('ADMIN_PASSKEYS_ENABLED', false);
    final adminPasskeyRpId = read('ADMIN_RP_ID', '').trim();
    final adminPasskeyRpName = read('ADMIN_RP_NAME', 'Cotton Admin').trim();
    if (adminPasskeyRpName.isEmpty || adminPasskeyRpName.length > 64) {
      throw const FormatException('ADMIN_RP_NAME must be 1..64 chars');
    }
    final adminPasskeyOriginsRaw = readOptional('ADMIN_ORIGINS');
    final adminPasskeyOrigins = (adminPasskeyOriginsRaw ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    for (final origin in adminPasskeyOrigins) {
      final uri = Uri.tryParse(origin);
      final valid = uri != null &&
          uri.hasScheme &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          uri.fragment.isEmpty &&
          uri.query.isEmpty &&
          (uri.path.isEmpty || uri.path == '/');
      if (!valid) {
        throw FormatException(
            'Invalid ADMIN_ORIGINS entry: $origin (use explicit http(s) origin)');
      }
      if (isProd && uri.scheme != 'https') {
        throw const FormatException(
            'ADMIN_ORIGINS must use https in production');
      }
    }
    final adminPasskeyChallengeTtlSeconds = readInt(
        'ADMIN_PASSKEY_CHALLENGE_TTL_SECONDS', '300',
        min: 60, max: 600);
    final adminPasskeyPasswordlessEnabled =
        readBool('ADMIN_PASSKEY_PASSWORDLESS_ENABLED', false);
    final adminAuditRetentionDays =
        readInt('ADMIN_AUDIT_RETENTION_DAYS', '0', min: 0, max: 36500);
    if (adminPasskeysEnabled) {
      if (adminPasskeyRpId.isEmpty) {
        throw const FormatException(
            'ADMIN_RP_ID is required when ADMIN_PASSKEYS_ENABLED=true');
      }
      if (adminPasskeyRpId.contains('://') ||
          adminPasskeyRpId.contains('/') ||
          adminPasskeyRpId.contains(':')) {
        throw const FormatException(
            'ADMIN_RP_ID must be a host name (no scheme/port/path)');
      }
      if (adminPasskeyOrigins.isEmpty) {
        throw const FormatException(
            'ADMIN_ORIGINS is required when ADMIN_PASSKEYS_ENABLED=true');
      }
    }

    final resendApiKey = readOptional('RESEND_API_KEY');
    final emailFrom = readOptional('EMAIL_FROM');
    final emailLogCodes = readBool('EMAIL_LOG_CODES', false);
    if (resendApiKey != null && emailFrom == null) {
      throw const FormatException(
          'EMAIL_FROM is required when RESEND_API_KEY is set');
    }
    if (emailFrom != null &&
        !RegExp(r'^([^<>\r\n]+ <[^<>@\s]+@[^<>@\s]+>|[^<>@\s]+@[^<>@\s]+)$')
            .hasMatch(emailFrom)) {
      throw const FormatException(
          'EMAIL_FROM must look like "name@example.com" or "Name <name@example.com>"');
    }
    if (emailLogCodes && isProd) {
      throw const FormatException(
          'EMAIL_LOG_CODES must not be used in production');
    }
    if (isProd && resendApiKey == null) {
      stderr.writeln(
          'WARN: RESEND_API_KEY is not set; new accounts are not asked to verify their email.');
    }
    final emailRateLimit = RateLimitPolicy(
      maxRequests: readInt('RATE_LIMIT_EMAIL_MAX', '20', min: 1),
      windowSeconds: readInt('RATE_LIMIT_EMAIL_WINDOW_SECONDS', '3600', min: 1),
    );

    final androidVersion = readOptional('ANDROID_APP_VERSION');
    final androidApp =
        androidVersion == null || readOptional('ANDROID_APP_BUILD') == null
            ? null
            : (
                version: androidVersion,
                build: readInt('ANDROID_APP_BUILD', '', min: 1),
              );

    return AppConfig(
      port: port,
      corsOrigin: corsOrigin,
      corsOrigins: corsOrigins,
      dbPath: dbPath,
      bodyLimitBytes: bodyLimitBytes,
      trustProxy: trustProxy,
      defaultRateLimit:
          RateLimitPolicy(maxRequests: rlMax, windowSeconds: rlWin),
      authRateLimit:
          RateLimitPolicy(maxRequests: authMax, windowSeconds: authWin),
      syncRateLimit:
          RateLimitPolicy(maxRequests: syncMax, windowSeconds: syncWin),
      databaseUrl: databaseUrl,
      appEnv: appEnv,
      version: readOptional('IMAGE_TAG'),
      androidApp: androidApp,
      logFormat: logFormat,
      metricsToken: metricsToken,
      rateLimitStore: rateLimitStore,
      redisUrl: redisUrl,
      rateLimitKeyPrefix: rateLimitKeyPrefix,
      rateLimitFailOpen: rateLimitFailOpen,
      requestTimeoutSeconds: requestTimeoutSeconds,
      adminConsoleEnabled: adminConsoleEnabled,
      adminBootstrapUsername: adminBootstrapUsername,
      adminBootstrapPassword: adminBootstrapPassword,
      adminAccessTokenTtlSeconds: adminAccessTokenTtlSeconds,
      adminAuthRateLimit: RateLimitPolicy(
          maxRequests: adminAuthMax, windowSeconds: adminAuthWin),
      adminMfaRateLimit: RateLimitPolicy(
          maxRequests: adminMfaMax, windowSeconds: adminMfaWin),
      adminRateLimit:
          RateLimitPolicy(maxRequests: adminMax, windowSeconds: adminWin),
      adminMfaIssuer: adminMfaIssuer,
      adminMfaRequired: adminMfaRequired,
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
      resendApiKey: resendApiKey,
      emailFrom: emailFrom,
      emailLogCodes: emailLogCodes,
      emailRateLimit: emailRateLimit,
    );
  }
}
