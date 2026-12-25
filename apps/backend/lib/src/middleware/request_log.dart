import 'package:shelf/shelf.dart';

import '../metrics.dart';
import 'request_id.dart';

/// JSON structured request logging. Logs only safe metadata (no bodies/tokens/ciphertext).
Middleware jsonRequestLogMiddleware(JsonLogger logger) {
  return (Handler innerHandler) {
    return (Request request) async {
      final sw = Stopwatch()..start();
      Response response;
      try {
        response = await innerHandler(request);
      } catch (e) {
        sw.stop();
        logger.error('request_error', {
          'request_id': request.context[requestIdContextKey],
          'method': request.method,
          'path': '/${request.url.path}',
          'duration_ms': sw.elapsedMilliseconds,
          'error_type': e.runtimeType.toString(),
        });
        rethrow;
      }
      sw.stop();
      logger.info('request', {
        'request_id': request.context[requestIdContextKey],
        'method': request.method,
        'path': '/${request.url.path}',
        'status': response.statusCode,
        'duration_ms': sw.elapsedMilliseconds,
      });
      return response;
    };
  };
}

/// Metrics middleware (counts responses by status). Safe counters only.
Middleware metricsMiddleware(AppMetrics metrics) {
  return (Handler innerHandler) {
    return (Request request) async {
      final req = request.change(context: {
        ...request.context,
        metricsContextKey: metrics,
      });
      try {
        final response = await innerHandler(req);
        metrics.recordResponse(response.statusCode);
        return response;
      } catch (e) {
        metrics.recordResponse(500);
        rethrow;
      }
    };
  };
}
