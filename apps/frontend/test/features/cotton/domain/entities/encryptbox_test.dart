import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EncryptBox entity', () {
    EncryptBox sample({
      int? id = 1,
      DateTime? latestDecryptionAt,
      DateTime? scheduleAt,
      DateTime? deletedAt,
    }) {
      return EncryptBox(
        id: id,
        algorithm: 'AesGcm',
        userId: 42,
        codecrypt: 123,
        cipherText: [1, 2, 3, 4],
        nonce: [5, 6, 7],
        mac: [8, 9, 10],
        secretKey: [11, 12, 13, 14],
        wrappedKey: '1.1.n.c.m',
        latestDecryptionAt: latestDecryptionAt,
        scheduleAt: scheduleAt,
        deletedAt: deletedAt,
      );
    }

    test('happy path: toDbMap/fromDbMap roundtrip preserves data', () {
      final box = sample(
        latestDecryptionAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
        scheduleAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
      );

      final map = box.toDbMap();
      final restored = EncryptBoxDbX.fromDbMap(map);

      expect(restored, equals(box));
    });

    test('edge case: nullable dates are preserved as null', () {
      final box = sample(latestDecryptionAt: null, scheduleAt: null, deletedAt: null);
      final restored = EncryptBoxDbX.fromDbMap(box.toDbMap());

      expect(restored.latestDecryptionAt, isNull);
      expect(restored.scheduleAt, isNull);
      expect(restored.deletedAt, isNull);
    });

    test('edge case: empty list fields roundtrip', () {
      final box = EncryptBox(
        id: 2,
        algorithm: 'Xchacha20',
        userId: 1,
        codecrypt: 0,
        cipherText: const [],
        nonce: const [],
        mac: const [],
        secretKey: const [],
      );

      final restored = EncryptBoxDbX.fromDbMap(box.toDbMap());
      expect(restored.cipherText, isEmpty);
      expect(restored.nonce, isEmpty);
      expect(restored.mac, isEmpty);
      expect(restored.secretKey, isEmpty);
    });

    test('negative/regression: fromDbMap rejects malformed cipherText json', () {
      final bad = {
        'id': 1,
        'algorithm': 'AesGcm',
        'userId': 1,
        'codecrypt': 1,
        'cipherText': 'not-json',
        'nonce': '[1]',
        'mac': '[1]',
        'secretKey': '[1]',
        'latestDecryptionAt': null,
        'scheduleAt': null,
        'deletedAt': null,
      };

      expect(() => EncryptBoxDbX.fromDbMap(bad), throwsA(isA<FormatException>()));
    });

    test('happy path: JSON serialization roundtrip', () {
      final box = sample();
      final json = box.toJson();
      final restored = EncryptBox.fromJson(json);
      expect(restored, equals(box));
    });
  });
}
