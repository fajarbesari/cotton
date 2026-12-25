import 'dart:io';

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
  final String logFormat; // 'text' | 'json'
  final String? metricsToken;
  final String rateLimitStore; // 'memory' | 'redis'
  final String? redisUrl;
  final String rateLimitKeyPrefix;
  final bool rateLimitFailOpen;
  final int requestTimeoutSeconds;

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
    required this.logFormat,
    required this.metricsToken,
    required this.rateLimitStore,
    required this.redisUrl,
    required this.rateLimitKeyPrefix,
    required this.rateLimitFailOpen,
    required this.requestTimeoutSeconds,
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
      logFormat: logFormat,
      metricsToken: metricsToken,
      rateLimitStore: rateLimitStore,
      redisUrl: redisUrl,
      rateLimitKeyPrefix: rateLimitKeyPrefix,
      rateLimitFailOpen: rateLimitFailOpen,
      requestTimeoutSeconds: requestTimeoutSeconds,
    );
  }
}
