import 'dart:convert';
import 'dart:io';

/// Request context key for [AppMetrics].
const String metricsContextKey = 'cotton.metrics';

/// Minimal safe in-process counters. No secrets, no payloads, no PII.
class AppMetrics {
  int requestsTotal = 0;
  int responses2xx = 0;
  int responses4xx = 0;
  int responses5xx = 0;
  int responses401 = 0;
  int responses403 = 0;
  int responses404 = 0;
  int responses409 = 0;
  int responses413 = 0;
  int responses429 = 0;
  int rateLimitStoreErrors = 0;
  int requestTimeouts = 0;

  // Verification emails, for the admin console. Not part of [toJson].
  int emailsAccepted = 0;
  int emailsFailed = 0;
  DateTime? lastEmailAcceptedAt;
  DateTime? lastEmailFailedAt;

  void recordEmailAccepted() {
    emailsAccepted++;
    lastEmailAcceptedAt = DateTime.now().toUtc();
  }

  void recordEmailFailed() {
    emailsFailed++;
    lastEmailFailedAt = DateTime.now().toUtc();
  }

  /// Increment by named key (used for domain-specific safe counters).
  final Map<String, int> named = <String, int>{};

  void incNamed(String name, [int by = 1]) {
    named[name] = (named[name] ?? 0) + by;
  }

  void recordResponse(int statusCode) {
    requestsTotal++;
    if (statusCode >= 200 && statusCode < 300) responses2xx++;
    if (statusCode >= 400 && statusCode < 500) responses4xx++;
    if (statusCode >= 500 && statusCode < 600) responses5xx++;
    switch (statusCode) {
      case 401:
        responses401++;
        break;
      case 403:
        responses403++;
        break;
      case 404:
        responses404++;
        break;
      case 409:
        responses409++;
        break;
      case 413:
        responses413++;
        break;
      case 429:
        responses429++;
        break;
    }
  }

  Map<String, Object?> toJson() {
    return {
      'requests_total': requestsTotal,
      'responses_2xx': responses2xx,
      'responses_4xx': responses4xx,
      'responses_5xx': responses5xx,
      'responses_401': responses401,
      'responses_403': responses403,
      'responses_404': responses404,
      'responses_409': responses409,
      'responses_413': responses413,
      'responses_429': responses429,
      'rate_limit_store_errors': rateLimitStoreErrors,
      'request_timeouts': requestTimeouts,
      if (named.isNotEmpty) 'named': Map<String, int>.from(named),
    };
  }
}

/// Structured JSON line logger to stdout/stderr (no secrets/bodies/tokens).
class JsonLogger {
  const JsonLogger();

  void info(String event, Map<String, Object?> fields) {
    _write('info', event, fields);
  }

  void warn(String event, Map<String, Object?> fields) {
    _write('warn', event, fields);
  }

  void error(String event, Map<String, Object?> fields) {
    _write('error', event, fields);
  }

  void _write(String level, String event, Map<String, Object?> fields) {
    final line = jsonEncode({
      'ts': DateTime.now().toUtc().toIso8601String(),
      'level': level,
      'event': event,
      ...fields,
    });
    if (level == 'error') {
      stderr.writeln(line);
    } else {
      stdout.writeln(line);
    }
  }
}
