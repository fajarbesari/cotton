import 'dart:async';

import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/services/schedule_reminder_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

EncryptBox _note(DateTime scheduleAt) => EncryptBox(
  id: 1,
  algorithm: 'AesGcm',
  userId: 1,
  codecrypt: 1,
  cipherText: const [],
  nonce: const [],
  mac: const [],
  secretKey: const [],
  scheduleAt: scheduleAt,
);

void main() {
  testWidgets('a reminder weeks ahead waits, with timers browsers can keep', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('x'))));
    final context = tester.element(find.text('x'));
    final service = ScheduleReminderService();
    var due = 0;
    var longest = Duration.zero;
    runZoned(
      () => service.scheduleFor(
        _note(DateTime.now().add(const Duration(days: 40))),
        context,
        onDue: () => due++,
      ),
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          if (duration > longest) longest = duration;
          return parent.createTimer(zone, duration, callback);
        },
      ),
    );

    await tester.pump(const Duration(days: 39, hours: 23));
    expect(due, 0);
    // 15 minutes before the end is the reminder, 5 minutes before it is ready.
    await tester.pump(const Duration(minutes: 50));
    expect(due, 1);
    await tester.pump(const Duration(minutes: 10));
    expect(due, 2);
    expect(longest.inMilliseconds, lessThan(1 << 31));
  });

  testWidgets('a cancelled reminder never comes', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('x'))));
    final service = ScheduleReminderService();
    var due = 0;
    service.scheduleFor(
      _note(DateTime.now().add(const Duration(days: 40))),
      tester.element(find.text('x')),
      onDue: () => due++,
    );
    await tester.pump(const Duration(days: 3));
    service.cancel();
    await tester.pump(const Duration(days: 60));
    expect(due, 0);
  });
}
