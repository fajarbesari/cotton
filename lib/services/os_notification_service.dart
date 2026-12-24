import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../features/crypnote/domain/entities/encryptbox.dart';

class OsNotificationService {
  static const _channel = MethodChannel('crypnote/notifications');
  bool? _permissionGranted;
  Future<bool>? _permissionFuture;

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void setRouteHandler(void Function(String route) onRoute) {
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onRoute') {
        final route = call.arguments;
        if (route is String && route.isNotEmpty) onRoute(route);
      }
    });
  }

  Future<String?> getInitialRoute() async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialRoute');
    } catch (_) {
      return null;
    }
  }

  Future<bool> ensurePermission() async {
    if (!_supported) return false;
    if (_permissionGranted == true) return true;
    _permissionFuture ??= _requestPermission();
    return _permissionFuture!;
  }

  Future<bool> _requestPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestPermission');
      final granted = ok ?? false;
      _permissionGranted = granted;
      return granted;
    } catch (_) {
      _permissionGranted = false;
      return false;
    }
  }

  /// Schedules OS reminders for a scheduled note. Returns whether notification
  /// permission is granted (false on unsupported platforms / denied).
  Future<bool> scheduleForEncryptBox(EncryptBox box) async {
    if (!_supported) return false;
    if (box.id == null) return false;
    if (box.scheduleAt == null || !box.reminderEnabled) {
      await cancelForEncryptBoxId(box.id!);
      return false;
    }

    final now = DateTime.now();
    final scheduleAt = box.scheduleAt!;
    final readyAt = scheduleAt.subtract(const Duration(minutes: 5));
    final beforeReadyAt = readyAt.subtract(const Duration(minutes: 10));

    try {
      if (beforeReadyAt.isAfter(now)) {
        await _channel.invokeMethod('schedule', {
          'id': _idFor(box.id!, 1),
          'encryptBoxId': box.id,
          'title': 'Crypnote reminder',
          'body': 'A scheduled note will be ready to decrypt in 10 minutes.',
          'triggerAtMillis': beforeReadyAt.millisecondsSinceEpoch,
        });
      }
      // If already past, do not cancel: the alarm may be firing now.

      if (readyAt.isAfter(now)) {
        await _channel.invokeMethod('schedule', {
          'id': _idFor(box.id!, 2),
          'encryptBoxId': box.id,
          'title': 'Crypnote ready',
          'body': 'A scheduled note is ready to decrypt now (5 minutes left).',
          'triggerAtMillis': readyAt.millisecondsSinceEpoch,
        });
      }
      // If already past, do not cancel: the alarm may be firing now.
    } catch (_) {
      // best-effort; in-app fallback remains
    }

    // Request permission after scheduling so alarms are not blocked by the dialog.
    if (_permissionGranted == true) return true;
    unawaited(ensurePermission());
    return _permissionGranted ?? false;
  }

  Future<void> cancelForEncryptBoxId(int encryptBoxId) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod('cancel', {'id': _idFor(encryptBoxId, 1)});
      await _channel.invokeMethod('cancel', {'id': _idFor(encryptBoxId, 2)});
    } catch (_) {}
  }

  int _idFor(int encryptBoxId, int kind) => encryptBoxId * 10 + kind;
}
