import 'dart:convert';

import 'package:crypnote/core/exceptions/crypnote_exception.dart';
import 'package:crypnote/features/crypnote/domain/entities/encryptbox.dart';
import 'package:crypnote/services/encryptor_service.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SecretKeyHelper', () {
    final helper = SecretKeyHelper();

    test('happy path: createSecretKey returns 32-byte key', () async {
      final key = await helper.createSecretKey();
      final bytes = await key.extractBytes();
      expect(bytes.length, 32);
    });

    test('happy path: keyChanger truncates to 16 bytes for AesGcm 128', () async {
      final key = await helper.createSecretKey();
      final changed = await helper.keyChanger(AesGcm.with128bits(), key);
      final bytes = await changed.extractBytes();
      expect(bytes.length, 16);
    });

    test('edge case: keyChanger keeps key for non-AES-128 ciphers', () async {
      final key = await helper.createSecretKey();
      final original = await key.extractBytes();
      final changed = await helper.keyChanger(Chacha20.poly1305Aead(), key);
      final changedBytes = await changed.extractBytes();
      expect(changedBytes, original);
    });
  });

  group('CipherX / SecretKeyX extensions', () {
    test('happy path: cipher name roundtrip', () {
      for (final cipher in CipherX.ciphers) {
        final name = cipher.name;
        final restored = CipherX.fromName(name);
        expect(restored.name, name);
      }
    });

    test('negative: unknown cipher name throws', () {
      expect(() => CipherX.fromName('Unknown'), throwsA(isA<UnsupportedError>()));
    });

    test('happy path: secret key string roundtrip', () async {
      final key = SecretKey(List<int>.generate(32, (i) => i));
      final encoded = await key.asString;
      final restored = SecretKeyX.fromName(encoded);

      expect(await restored.extractBytes(), await key.extractBytes());
      expect(jsonDecode(encoded), isA<List>());
    });
  });

  group('Encrypt/Decrypt integration (crypto flow)', () {
    final helper = SecretKeyHelper();

    Future<EncryptBox> encryptToBox({
      required Cipher algorithm,
      required SecretKey secretKey,
      required String plainText,
    }) async {
      final sc = await helper.keyChanger(algorithm, secretKey);
      final modifiedKey = await sc.extractBytes();
      final wand = await algorithm.newCipherWandFromSecretKey(sc);
      final secretBox = await wand.encryptString(plainText);

      return EncryptBox(
        algorithm: algorithm.name,
        userId: 1,
        codecrypt: 999,
        cipherText: secretBox.cipherText,
        nonce: secretBox.nonce,
        mac: secretBox.mac.bytes,
        secretKey: modifiedKey,
      );
    }

    Future<String> decryptBox(EncryptBox box) async {
      final al = CipherX.fromName(box.algorithm);
      final wand = await al.newCipherWandFromSecretKey(SecretKey(box.secretKey));
      return wand.decryptString(
        SecretBox(box.cipherText, nonce: box.nonce, mac: Mac(box.mac)),
      );
    }

    test('happy path: encrypt then decrypt returns original text (AES-GCM)', () async {
      final key = await helper.createSecretKey();
      final box = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: 'hello crypnote',
      );

      final decrypted = await decryptBox(box);
      expect(decrypted, 'hello crypnote');
    });

    test('happy path: works for all supported ciphers', () async {
      final key = await helper.createSecretKey();
      for (final cipher in CipherX.ciphers) {
        final box = await encryptToBox(
          algorithm: cipher,
          secretKey: key,
          plainText: 'cipher-${cipher.name}',
        );
        final decrypted = await decryptBox(box);
        expect(decrypted, 'cipher-${cipher.name}', reason: cipher.name);
      }
    });

    test('edge case: empty string encrypt/decrypt', () async {
      final key = await helper.createSecretKey();
      final box = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: '',
      );
      expect(await decryptBox(box), '');
    });

    test('edge case: unicode and long text', () async {
      final key = await helper.createSecretKey();
      final text = 'Halo 🔐 世界\n' * 200;
      final box = await encryptToBox(
        algorithm: Chacha20.poly1305Aead(),
        secretKey: key,
        plainText: text,
      );
      expect(await decryptBox(box), text);
    });

    test('negative: wrong secret key fails to decrypt', () async {
      final key = await helper.createSecretKey();
      final box = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: 'top secret',
      );

      final tampered = box.copyWith(secretKey: List<int>.filled(16, 1));
      await expectLater(() => decryptBox(tampered), throwsA(anything));
    });

    test('negative: tampered cipher text fails to decrypt', () async {
      final key = await helper.createSecretKey();
      final box = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: 'top secret',
      );

      final badCipher = List<int>.from(box.cipherText);
      badCipher[0] = badCipher[0] ^ 0xFF;
      final tampered = box.copyWith(cipherText: badCipher);
      await expectLater(() => decryptBox(tampered), throwsA(anything));
    });

    test('regression: different plaintext produces different ciphertext (nonce)', () async {
      final key = await helper.createSecretKey();
      final a = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: 'same',
      );
      final b = await encryptToBox(
        algorithm: AesGcm.with128bits(),
        secretKey: key,
        plainText: 'same',
      );
      // nonces should differ, so ciphertext/mac likely differ
      expect(a.nonce == b.nonce && a.cipherText == b.cipherText, isFalse);
    });
  });
}
