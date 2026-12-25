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
  final String? databaseUrl;
  final String? jwtSecret;

  const AppConfig({
    required this.port,
    required this.corsOrigin,
    required this.databaseUrl,
    required this.jwtSecret,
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
    if (port == null || port <= 0) {
      throw FormatException('Invalid PORT: $portRaw');
    }

    return AppConfig(
      port: port,
      corsOrigin: read('CORS_ORIGIN', '*'),
      databaseUrl: readOptional('DATABASE_URL'),
      jwtSecret: readOptional('JWT_SECRET'),
    );
  }
}
