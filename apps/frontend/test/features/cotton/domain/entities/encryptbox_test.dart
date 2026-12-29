import 'dart:convert';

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
        latestDecryptionAt: DateTime(2026, 1, 2, 3, 4, 5),
        scheduleAt: DateTime(2026, 2, 3, 4, 5, 6),
      );

      final map = box.toDbMap();
      final restored = EncryptBoxDbX.fromDbMap(map);

      expect(restored, equals(box));
    });

    test('dates are stored in UTC and shown in local time', () {
      final local = DateTime(2026, 2, 3, 4, 5, 6);
      final map = sample(
        latestDecryptionAt: local,
        scheduleAt: local,
        deletedAt: local,
      ).toDbMap();
      for (final name in ['latestDecryptionAt', 'scheduleAt', 'deletedAt']) {
        // Without the zone, a server elsewhere would read another moment.
        expect(map[name], endsWith('Z'), reason: name);
        expect(DateTime.parse(map[name] as String).isAtSameMomentAs(local), isTrue);
      }
      final restored = EncryptBoxDbX.fromDbMap(map);
      expect(restored.latestDecryptionAt!.isUtc, isFalse);
      expect(restored.scheduleAt, local);
      expect(restored.deletedAt, local);
    });

    test('dates that older versions stored without a zone keep their time', () {
      final map = sample().toDbMap()..['scheduleAt'] = '2026-02-03T04:05:06.000';
      expect(EncryptBoxDbX.fromDbMap(map).scheduleAt, DateTime(2026, 2, 3, 4, 5, 6));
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

    group('a shortened algorithm name from an earlier web release', () {
      Map<String, dynamic> row({
        required int nonce,
        int key = 0,
        String? wrappedKey,
      }) => {
        ...sample().toDbMap(),
        'algorithm': 'minified:Zd',
        'nonce': '${List.filled(nonce, 1)}',
        'secretKey': '${List.filled(key, 2)}',
        'wrappedKey': wrappedKey,
      };
      String wrapped(int key) =>
          '1.3.bm9uY2U=.${base64Encode(List.filled(key, 9))}.bWFj';

      for (final (name, key, nonce) in [
        ('AesGcm', 16, 12),
        ('Chacha20', 32, 12),
        ('Xchacha20', 32, 24),
      ]) {
        test('is read as $name', () {
          for (final map in [
            row(nonce: nonce, key: key),
            row(nonce: nonce, wrappedKey: wrapped(key)),
          ]) {
            final box = EncryptBoxDbX.fromDbMap(map);
            expect(box.algorithm, name);
            expect(box.toDbMap()['algorithm'], name);
          }
        });
      }

      test('stays when the lengths fit no cipher', () {
        for (final map in [
          row(nonce: 12),
          row(nonce: 7, key: 16),
          row(nonce: 12, wrappedKey: 'damaged'),
          row(nonce: 12, wrappedKey: '1.1.n.?.m'),
        ]) {
          expect(EncryptBoxDbX.fromDbMap(map).algorithm, 'minified:Zd');
        }
      });

      test('other names are never changed', () {
        final map = {...row(nonce: 12, key: 16), 'algorithm': 'Future'};
        expect(EncryptBoxDbX.fromDbMap(map).algorithm, 'Future');
      });
    });

    test('happy path: JSON serialization roundtrip', () {
      final box = sample();
      final json = box.toJson();
      final restored = EncryptBox.fromJson(json);
      expect(restored, equals(box));
    });
  });
}
