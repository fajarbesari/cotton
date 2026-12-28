import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/l10n/app_localization_fr.dart';
import 'package:cotton/services/os_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cotton/notifications');
  final calls = <MethodCall>[];
  var exact = false;

  setUpAll(initializeDateFormatting);
  setUp(() {
    calls.clear();
    exact = false;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return c.method == 'canScheduleExact' ? exact : true;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('reminders are translated and end when they stop being true', () async {
    final scheduleAt = DateTime(2099, 12, 28, 22, 9);
    await OsNotificationService(
      l10n: AppLocalizationsFr.new,
    ).scheduleForEncryptBox(
      EncryptBox(
        id: 4,
        algorithm: 'AesGcm',
        userId: 1,
        codecrypt: 600,
        cipherText: const [1],
        nonce: const [1],
        mac: const [1],
        secretKey: const [1],
        scheduleAt: scheduleAt,
      ),
    );

    final [soon, ready] = [
      for (final c in calls)
        if (c.method == 'schedule') c.arguments as Map,
    ];
    final opensAt = DateTime(2099, 12, 28, 22, 4).millisecondsSinceEpoch;
    expect(soon['expiresAtMillis'], opensAt);
    expect(ready['triggerAtMillis'], opensAt);
    expect(ready['expiresAtMillis'], scheduleAt.millisecondsSinceEpoch);
    expect(ready['title'], 'Note planifiée prête');
    expect(ready['body'], contains('10:09'));
  });

  test(
    'asks for on-time alarms once, and only while they are denied',
    () async {
      final denied = OsNotificationService();
      expect(await denied.shouldAskForExactReminders(), isTrue);
      expect(await denied.shouldAskForExactReminders(), isFalse);

      exact = true;
      expect(
        await OsNotificationService().shouldAskForExactReminders(),
        isFalse,
      );
    },
  );
}
