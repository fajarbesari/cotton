import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Result of a rate-limit hit.
class RateLimitHit {
  const RateLimitHit({required this.count, required this.windowStart});

  final int count;
  final DateTime windowStart;
}

/// Pluggable store for rate-limit counters.
///
/// Implementations MUST be safe for the deployment mode they target:
/// - [InMemoryRateLimitStore]: single-process only.
/// - [RedisRateLimitStore]: multi-instance safe fixed-window counters.
abstract class RateLimitStore {
  /// Atomically increments the counter for [key] within [window] and returns
  /// the updated count and window start.
  Future<RateLimitHit> hit(String key, Duration window);

  /// Optional cleanup / connection close.
  Future<void> close() async {}

  /// Human-readable backend name for diagnostics/logs.
  String get name;
}

/// In-memory fixed-window store (single process).
class InMemoryRateLimitStore implements RateLimitStore {
  final Map<String, _Bucket> _buckets = <String, _Bucket>{};
  DateTime _lastSweep = DateTime.now().toUtc();

  @override
  String get name => 'memory';

  @override
  Future<RateLimitHit> hit(String key, Duration window) async {
    final now = DateTime.now().toUtc();
    _maybeSweep(now, window);

    final bucket = _buckets.putIfAbsent(key, () => _Bucket(now, window));
    if (now.difference(bucket.windowStart) >= window) {
      bucket.windowStart = now;
      bucket.count = 0;
    }
    bucket.count++;
    return RateLimitHit(count: bucket.count, windowStart: bucket.windowStart);
  }

  void _maybeSweep(DateTime now, Duration window) {
    if (now.difference(_lastSweep) < window) return;
    _lastSweep = now;
    // Windows differ between buckets, so each is judged by its own.
    _buckets
        .removeWhere((_, b) => now.difference(b.windowStart) > b.window * 2);
  }

  @override
  Future<void> close() async {
    _buckets.clear();
  }
}

class _Bucket {
  _Bucket(this.windowStart, this.window);
  DateTime windowStart;
  final Duration window;
  int count = 0;
}

/// Minimal Redis-backed fixed-window store using RESP over TCP.
///
/// Multi-instance safe: uses atomic INCR + EXPIRE on a windowed key.
/// No external Dart Redis package dependency.
///
/// Keying semantics: the caller provides a fully-qualified key that already
/// includes environment/app prefix, client identity, and bucket name. This
/// store adds only the window bucket suffix (`:w:<windowId>`).
///
/// NOTE: Minimal RESP client (AUTH/SELECT/INCR/EXPIRE/TTL/PING/QUIT). For
/// production at scale, prefer a hardened Redis client and managed Redis.
class RedisRateLimitStore implements RateLimitStore {
  RedisRateLimitStore._(this._uri, this._socket, this._commandTimeout) {
    _reader = _RespReader(_socket);
  }

  final Uri _uri;
  final Socket _socket;
  final Duration _commandTimeout;
  late final _RespReader _reader;
  Future<void> _sendQueue = Future<void>.value();
  bool _closed = false;

  @override
  String get name => 'redis';

  static Future<RedisRateLimitStore> connect(
    String redisUrl, {
    Duration connectTimeout = const Duration(seconds: 3),
    Duration commandTimeout = const Duration(seconds: 2),
  }) async {
    final uri = Uri.parse(redisUrl);
    if (uri.scheme != 'redis' && uri.scheme != 'rediss') {
      throw const FormatException(
          'REDIS_URL must use redis:// or rediss:// scheme');
    }
    final host = uri.host.isEmpty ? '127.0.0.1' : uri.host;
    final port = uri.hasPort ? uri.port : 6379;
    final socket = uri.scheme == 'rediss'
        ? await SecureSocket.connect(host, port, timeout: connectTimeout)
        : await Socket.connect(host, port, timeout: connectTimeout);
    socket.setOption(SocketOption.tcpNoDelay, true);
    final store = RedisRateLimitStore._(uri, socket, commandTimeout);
    try {
      await store._initialize().timeout(commandTimeout);
    } catch (_) {
      await socket.close();
      rethrow;
    }
    return store;
  }

  Future<void> _initialize() async {
    // AUTH if password present (redis://:password@host or redis://user:password@host)
    final userInfo = _uri.userInfo;
    if (userInfo.isNotEmpty) {
      String? user;
      String pass;
      if (userInfo.contains(':')) {
        final idx = userInfo.indexOf(':');
        user = Uri.decodeComponent(userInfo.substring(0, idx));
        pass = Uri.decodeComponent(userInfo.substring(idx + 1));
      } else {
        pass = Uri.decodeComponent(userInfo);
      }
      if (user != null && user.isNotEmpty && user != 'default') {
        await _command(['AUTH', user, pass]);
      } else if (pass.isNotEmpty) {
        await _command(['AUTH', pass]);
      }
    }

    // SELECT db if path like /0
    final path = _uri.path;
    if (path.isNotEmpty && path != '/') {
      final dbIndex = path.startsWith('/') ? path.substring(1) : path;
      if (dbIndex.isNotEmpty && dbIndex != '0') {
        await _command(['SELECT', dbIndex]);
      }
    }

    final pong = await _command(['PING']);
    if (pong is! String || pong.toUpperCase() != 'PONG') {
      throw StateError('Redis PING failed');
    }
  }

  @override
  Future<RateLimitHit> hit(String key, Duration window) async {
    if (_closed) {
      throw StateError('RedisRateLimitStore is closed');
    }
    final windowSeconds = window.inSeconds <= 0 ? 1 : window.inSeconds;
    final now = DateTime.now().toUtc();
    final windowId = now.millisecondsSinceEpoch ~/ (windowSeconds * 1000);
    final windowStartMs = windowId * windowSeconds * 1000;
    final windowStart =
        DateTime.fromMillisecondsSinceEpoch(windowStartMs, isUtc: true);
    // Key is already fully-qualified by caller; add window slot suffix.
    final bucketKey = '$key:w:$windowId';

    // Atomic increment for fixed window. EXPIRE is set on first hit.
    final count = await _command(['INCR', bucketKey]);
    if (count is! int) {
      throw StateError(
          'Redis INCR returned unexpected type: ${count.runtimeType}');
    }
    if (count == 1) {
      // Ensure expiry so counters don't leak. Small slack beyond window.
      await _command(['EXPIRE', bucketKey, '${windowSeconds + 5}']);
    } else if (count % 32 == 0) {
      // Best-effort safety net: if key somehow lost TTL (crash between INCR/EXPIRE),
      // restore it occasionally without an extra round-trip on every hit.
      final ttl = await _command(['TTL', bucketKey]);
      if (ttl is int && ttl < 0) {
        await _command(['EXPIRE', bucketKey, '${windowSeconds + 5}']);
      }
    }

    return RateLimitHit(count: count, windowStart: windowStart);
  }

  Future<Object?> _command(List<String> args) {
    // Serialize commands so RESP responses match requests on this single connection.
    final completer = Completer<Object?>();
    _sendQueue = _sendQueue.catchError((_) {}).then((_) async {
      try {
        final result = await _sendCommand(args);
        if (!completer.isCompleted) completer.complete(result);
      } catch (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<Object?> _sendCommand(List<String> args) async {
    final out = <int>[];
    void writeAscii(String s) => out.addAll(ascii.encode(s));
    writeAscii('*${args.length}\r\n');
    for (final arg in args) {
      final bytes = utf8.encode(arg);
      writeAscii('\$${bytes.length}\r\n');
      out.addAll(bytes);
      out.addAll(const [13, 10]); // CRLF
    }
    _socket.add(out);
    await _socket.flush().timeout(_commandTimeout);
    final value = await _reader.readObject().timeout(_commandTimeout);
    if (value is _RespError) {
      throw StateError('Redis error: ${value.message}');
    }
    return value;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _command(['QUIT']).timeout(const Duration(seconds: 1));
    } catch (_) {
      // ignore
    }
    await _reader.close();
    try {
      await _socket.close();
    } catch (_) {}
  }
}

class _RespError {
  const _RespError(this.message);
  final String message;
}

/// Minimal RESP reader over a socket stream.
class _RespReader {
  _RespReader(Socket socket) {
    _sub = socket.listen(
      (chunk) {
        _buffer.addAll(chunk);
        _drainWaiters();
      },
      onError: (Object e, StackTrace st) {
        _error = e;
        _drainWaiters();
      },
      onDone: () {
        _done = true;
        _drainWaiters();
      },
      cancelOnError: false,
    );
  }

  late final StreamSubscription<List<int>> _sub;
  final List<int> _buffer = <int>[];
  final List<Completer<void>> _waiters = <Completer<void>>[];
  Object? _error;
  bool _done = false;

  void _drainWaiters() {
    final waiters = List<Completer<void>>.from(_waiters);
    _waiters.clear();
    for (final w in waiters) {
      if (!w.isCompleted) w.complete();
    }
  }

  Future<void> _waitForData() async {
    if (_error != null) throw _error!;
    if (_buffer.isNotEmpty || _done) return;
    final c = Completer<void>();
    _waiters.add(c);
    await c.future;
    if (_error != null) throw _error!;
  }

  Future<Object?> readObject() async {
    while (true) {
      final parsed = _tryParse(_buffer, 0);
      if (parsed != null) {
        _buffer.removeRange(0, parsed.nextOffset);
        return parsed.value;
      }
      if (_done) {
        throw StateError(
            'Redis connection closed before a complete RESP object was received');
      }
      await _waitForData();
    }
  }

  _RespParseResult? _tryParse(List<int> buf, int offset) {
    if (offset >= buf.length) return null;
    final type = buf[offset];
    final lineEnd = _findCrlf(buf, offset + 1);
    if (lineEnd == null) return null;
    final line =
        utf8.decode(buf.sublist(offset + 1, lineEnd), allowMalformed: true);

    switch (type) {
      case 43: // '+'
        return _RespParseResult(line, lineEnd + 2);
      case 45: // '-'
        return _RespParseResult(_RespError(line), lineEnd + 2);
      case 58: // ':'
        final n = int.tryParse(line);
        if (n == null) {
          return _RespParseResult(
              _RespError('Invalid integer: $line'), lineEnd + 2);
        }
        return _RespParseResult(n, lineEnd + 2);
      case 36: // '$' bulk string
        final len = int.tryParse(line);
        if (len == null) {
          return _RespParseResult(
              _RespError('Invalid bulk length: $line'), lineEnd + 2);
        }
        if (len == -1) return _RespParseResult(null, lineEnd + 2);
        final start = lineEnd + 2;
        final end = start + len;
        if (buf.length < end + 2) return null;
        if (buf[end] != 13 || buf[end + 1] != 10) {
          return _RespParseResult(
              _RespError('Invalid bulk string terminator'), end + 2);
        }
        final value =
            utf8.decode(buf.sublist(start, end), allowMalformed: true);
        return _RespParseResult(value, end + 2);
      case 42: // '*' array
        final count = int.tryParse(line);
        if (count == null) {
          return _RespParseResult(
              _RespError('Invalid array length: $line'), lineEnd + 2);
        }
        if (count == -1) return _RespParseResult(null, lineEnd + 2);
        final items = <Object?>[];
        var next = lineEnd + 2;
        for (var i = 0; i < count; i++) {
          final item = _tryParse(buf, next);
          if (item == null) return null;
          items.add(item.value);
          next = item.nextOffset;
        }
        return _RespParseResult(items, next);
      default:
        // Inline reply fallback (should not happen for our commands).
        return _RespParseResult(line, lineEnd + 2);
    }
  }

  int? _findCrlf(List<int> buf, int start) {
    for (var i = start; i < buf.length - 1; i++) {
      if (buf[i] == 13 && buf[i + 1] == 10) return i;
    }
    return null;
  }

  Future<void> close() async {
    await _sub.cancel();
    _done = true;
    _drainWaiters();
  }
}

class _RespParseResult {
  const _RespParseResult(this.value, this.nextOffset);
  final Object? value;
  final int nextOffset;
}
