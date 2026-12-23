import 'package:crypnote/core/utils/extensions_encryptbox.dart';
import 'package:crypnote/features/crypnote/domain/entities/encryptbox.dart';
import 'package:crypnote/services/encryptor_service.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

/// Integration-style tests covering the core "encryption vault" feature end-to-end:
/// encrypt -> persist shape (db map) -> restore -> decrypt.
void main() {
  group('Encryption feature integration', () {
    final helper = SecretKeyHelper();

    Future<EncryptBox> createBox(String text, {DateTime? scheduleAt}) async {
      final algorithm = AesGcm.with128bits();
      final secretKey = await helper.createSecretKey();
      final sc = await helper.keyChanger(algorithm, secretKey);
      final wand = await algorithm.newCipherWandFromSecretKey(sc);
      final secretBox = await wand.encryptString(text);

      return EncryptBox(
        id: 99,
        algorithm: algorithm.name,
        userId: 1,
        codecrypt: 555,
        cipherText: secretBox.cipherText,
        nonce: secretBox.nonce,
        mac: secretBox.mac.bytes,
        secretKey: await sc.extractBytes(),
        scheduleAt: scheduleAt,
      );
    }

    Future<String> decrypt(EncryptBox box) async {
      final al = CipherX.fromName(box.algorithm);
      final wand = await al.newCipherWandFromSecretKey(SecretKey(box.secretKey));
      return wand.decryptString(
        SecretBox(box.cipherText, nonce: box.nonce, mac: Mac(box.mac)),
      );
    }

    test('happy path: full encrypt -> db serialize -> db restore -> decrypt', () async {
      final original = 'my private note';
      final box = await createBox(original, scheduleAt: DateTime.utc(2026, 12, 31));

      // simulate persistence
      final dbMap = box.toDbMap();
      final restored = EncryptBoxDbX.fromDbMap(dbMap);

      final decrypted = await decrypt(restored);
      expect(decrypted, original);
      expect(restored.scheduleAt, DateTime.utc(2026, 12, 31));
      expect(restored.userId, 1);
    });

    test('edge case: encryptbox uuid extension derives from mac', () async {
      final box = await createBox('x');
      final uuid = box.toUuid;
      expect(uuid, isNotEmpty);
      // implementation takes substring(1, 26) => length 25
      expect(uuid.length, 25);
      expect(uuid.contains('-'), isFalse);
    });

    test('negative path: wrong key after restore fails', () async {
      final box = await createBox('secret');
      final restored = EncryptBoxDbX.fromDbMap(box.toDbMap());
      final broken = restored.copyWith(secretKey: List<int>.filled(16, 0));

      await expectLater(() => decrypt(broken), throwsA(anything));
    });

    test('regression: scheduleAt/deletedAt/latestDecryptionAt survive db roundtrip', () async {
      final box = (await createBox('note')).copyWith(
        latestDecryptionAt: DateTime.utc(2026, 1, 1),
        deletedAt: DateTime.utc(2026, 1, 2),
      );
      final restored = EncryptBoxDbX.fromDbMap(box.toDbMap());

      expect(restored.latestDecryptionAt, DateTime.utc(2026, 1, 1));
      expect(restored.deletedAt, DateTime.utc(2026, 1, 2));
    });
  });
}
