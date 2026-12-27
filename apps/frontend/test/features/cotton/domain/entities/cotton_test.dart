import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  group('ImportanceLevel', () {
    test('happy path: fromInt maps known values', () {
      expect(ImportanceLevel.fromInt(1), ImportanceLevel.levelOne);
      expect(ImportanceLevel.fromInt(2), ImportanceLevel.levelTwo);
      expect(ImportanceLevel.fromInt(3), ImportanceLevel.levelThree);
      expect(ImportanceLevel.fromInt(4), ImportanceLevel.levelFour);
    });

    test('edge case: fromInt unknown/null defaults to levelFour', () {
      expect(ImportanceLevel.fromInt(null), ImportanceLevel.levelFour);
      expect(ImportanceLevel.fromInt(999), ImportanceLevel.levelFour);
    });

    test('happy path: fromName maps known names', () {
      expect(ImportanceLevel.fromName('levelOne'), ImportanceLevel.levelOne);
      expect(ImportanceLevel.fromName('levelFour'), ImportanceLevel.levelFour);
    });

    test('negative: fromName unknown/null defaults to levelFour', () {
      expect(ImportanceLevel.fromName('nope'), ImportanceLevel.levelFour);
      expect(ImportanceLevel.fromName(null), ImportanceLevel.levelFour);
    });
  });

  group('cotton entity', () {
    Cotton sample() {
      return Cotton(
        id: UuidValue.fromString('123e4567-e89b-12d3-a456-426614174000'),
        userId: 7,
        body: 'secret note',
        createdAt: DateTime.utc(2026, 3, 1, 10, 0, 0),
        isCompleted: true,
        importanceLevel: ImportanceLevel.levelTwo,
      );
    }

    test('happy path: toDbMap/fromDbMap roundtrip preserves data', () {
      final note = sample();
      final restored = CottonDbX.fromDbMap(note.toDbMap());

      expect(restored.id, note.id);
      expect(restored.userId, note.userId);
      expect(restored.body, note.body);
      expect(restored.createdAt, note.createdAt);
      expect(restored.isCompleted, note.isCompleted);
      expect(restored.importanceLevel, note.importanceLevel);
    });

    test('edge case: nullable createdAt roundtrips as null', () {
      final note = sample().copyWith(createdAt: null);
      final restored = CottonDbX.fromDbMap(note.toDbMap());
      expect(restored.createdAt, isNull);
    });

    test('regression: db map stores importance as int and reads it back', () {
      final note = sample().copyWith(importanceLevel: ImportanceLevel.levelThree);
      final map = note.toDbMap();
      expect(map['importanceLevel'], 3);
      final restored = CottonDbX.fromDbMap(map);
      expect(restored.importanceLevel, ImportanceLevel.levelThree);
    });

    test('negative: missing required field throws', () {
      final map = sample().toDbMap();
      map.remove('body');
      expect(() => CottonDbX.fromDbMap(map), throwsA(anything));
    });
  });
}
