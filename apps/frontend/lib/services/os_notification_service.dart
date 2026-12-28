import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localization.dart';
import '../l10n/app_localization_en.dart';
import '../features/cotton/domain/entities/encryptbox.dart';

class OsNotificationService {
  OsNotificationService({AppLocalizations Function()? l10n})
    : _l10n = l10n ?? AppLocalizationsEn.new;

  /// The app's language when a reminder is scheduled.
  final AppLocalizations Function() _l10n;
  bool _askedForExact = false;

  static const _channel = MethodChannel('cotton/notifications');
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

  /// Whether to ask for on-time alarms. Android 14 and later deny them until the
  /// user allows them, and then a reminder can arrive after the short unlock
  /// window has closed. True at most once per run of the app.
  Future<bool> shouldAskForExactReminders() async {
    if (!_supported || _askedForExact) return false;
    try {
      final exact = await _channel.invokeMethod<bool>('canScheduleExact');
      if (exact != false) return false;
      return _askedForExact = true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system screen for on-time alarms. Reminders that are already
  /// scheduled become exact as soon as the user allows it.
  Future<void> openExactReminderSettings() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } catch (_) {}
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

    final l10n = _l10n();
    try {
      if (beforeReadyAt.isAfter(now)) {
        await _channel.invokeMethod('schedule', {
          'id': _idFor(box.id!, 1),
          'encryptBoxId': box.id,
          'title': l10n.reminderSoonTitle,
          'body': l10n.reminderSoonBody,
          'triggerAtMillis': beforeReadyAt.millisecondsSinceEpoch,
          'expiresAtMillis': readyAt.millisecondsSinceEpoch,
        });
      }
      // If already past, do not cancel: the alarm may be firing now.

      if (readyAt.isAfter(now)) {
        await _channel.invokeMethod('schedule', {
          'id': _idFor(box.id!, 2),
          'encryptBoxId': box.id,
          'title': l10n.reminderReadyTitle,
          'body': l10n.reminderReadyBody(
            DateFormat('hh:mm a', l10n.localeName).format(scheduleAt),
          ),
          'triggerAtMillis': readyAt.millisecondsSinceEpoch,
          'expiresAtMillis': scheduleAt.millisecondsSinceEpoch,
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
