import 'package:crypnote/core/usesCase/date_and_time_use_case.dart';
import 'package:crypnote/core/utils/extensions_date_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DateTimeX extensions', () {
    test('happy path: formattedDate returns expected pattern', () {
      final dt = DateTime(2026, 3, 5, 9, 8, 7); // Thursday
      expect(dt.formattedDate, 'Thursday, 05/03/2026');
    });

    test('happy path: formattedTime returns HH:mm:ss AM/PM', () {
      final dt = DateTime(2026, 3, 5, 9, 8, 7);
      expect(dt.formattedTime, '09:08:07 AM');
    });

    test('edge case: formattedDayTime AM => Morning', () {
      final dt = DateTime(2026, 3, 5, 9, 0, 0);
      expect(dt.formattedDayTime, 'Morning');
    });

    test('edge case: formattedDayTime PM => Night', () {
      final dt = DateTime(2026, 3, 5, 21, 0, 0);
      expect(dt.formattedDayTime, 'Night');
    });

    test('negative/edge: midnight is AM (Morning)', () {
      final dt = DateTime(2026, 3, 5, 0, 0, 0);
      expect(dt.formattedDayTime, 'Morning');
    });
  });

  group('DateAndTimeUseCase', () {
    test('happy path: time getter returns non-empty formatted time', () {
      final useCase = DateAndTimeUseCase();
      final value = useCase.time;
      expect(value, isNotEmpty);
      expect(RegExp(r'^\d{2}:\d{2}:\d{2} (AM|PM)$').hasMatch(value), isTrue);
    });

    test('integration: countdown emits decreasing/valid duration strings', () async {
      final useCase = DateAndTimeUseCase();
      final until = DateTime.now().add(const Duration(seconds: 3));

      final values = await useCase.countdown(until).take(2).toList();
      expect(values, hasLength(2));
      // format like "0:00:02"
      expect(RegExp(r'^\d+:\d{2}:\d{2}$').hasMatch(values.first), isTrue);
    });
  });
}
