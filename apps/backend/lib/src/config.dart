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

class AppConfig {
  final int port;
  final String corsOrigin;
  final String dbPath;
  final int rateLimitMaxRequests;
  final int rateLimitWindowSeconds;
  final String? databaseUrl; // reserved for future non-sqlite backends

  const AppConfig({
    required this.port,
    required this.corsOrigin,
    required this.dbPath,
    required this.rateLimitMaxRequests,
    required this.rateLimitWindowSeconds,
    required this.databaseUrl,
  });

  factory AppConfig.fromEnv(Map<String, String> dotEnv) {
    String read(String key, String fallback) =>
        Platform.environment[key] ?? dotEnv[key] ?? fallback;
    String? readOptional(String key) {
      final v = Platform.environment[key] ?? dotEnv[key];
      if (v == null || v.isEmpty) return null;
      return v;
    }

    final portRaw = read('PORT', '3000');
    final port = int.tryParse(portRaw);
    if (port == null || port <= 0 || port > 65535) {
      throw FormatException('Invalid PORT: $portRaw');
    }

    final corsOrigin = read('CORS_ORIGIN', '*').trim();
    if (corsOrigin.isEmpty) {
      throw const FormatException('CORS_ORIGIN must not be empty');
    }

    final dbPath = read('DB_PATH', 'cotton_backend.db').trim();
    if (dbPath.isEmpty) {
      throw const FormatException('DB_PATH must not be empty');
    }

    final rlMaxRaw = read('RATE_LIMIT_MAX', '120');
    final rlMax = int.tryParse(rlMaxRaw);
    if (rlMax == null || rlMax <= 0) {
      throw FormatException('Invalid RATE_LIMIT_MAX: $rlMaxRaw');
    }
    final rlWinRaw = read('RATE_LIMIT_WINDOW_SECONDS', '60');
    final rlWin = int.tryParse(rlWinRaw);
    if (rlWin == null || rlWin <= 0) {
      throw FormatException('Invalid RATE_LIMIT_WINDOW_SECONDS: $rlWinRaw');
    }

    final databaseUrl = readOptional('DATABASE_URL');
    if (databaseUrl != null &&
        !databaseUrl.startsWith('sqlite:') &&
        !databaseUrl.startsWith('postgres:') &&
        !databaseUrl.startsWith('postgresql:')) {
      // Keep permissive but catch obvious misconfig.
      stderr.writeln('WARN: DATABASE_URL scheme not recognized; using DB_PATH/sqlite.');
    }

    return AppConfig(
      port: port,
      corsOrigin: corsOrigin,
      dbPath: dbPath,
      rateLimitMaxRequests: rlMax,
      rateLimitWindowSeconds: rlWin,
      databaseUrl: databaseUrl,
    );
  }
}
