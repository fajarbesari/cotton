import 'dart:io';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fakes.dart';

/// What the class name of a cipher looks like in a release web build.
class _ShortenedAesGcm extends DartAesGcm {
  _ShortenedAesGcm() : super(secretKeyLength: 16);
  @override
  String toString() => 'minified:Zd';
}

class _ShortenedChacha20 extends DartChacha20 {
  const _ShortenedChacha20()
    : super(macAlgorithm: const DartChacha20Poly1305AeadMacAlgorithm());
  @override
  String toString() => 'minified:xm';
}

class _ShortenedXchacha20 extends DartXchacha20 {
  _ShortenedXchacha20()
    : super(macAlgorithm: const DartChacha20Poly1305AeadMacAlgorithm());
  @override
  String toString() => 'minified:Cx';
}

void main() {
  late Directory dir;
  late Database db;
  late FakePreferences prefs;
  late FakeSecureStorage storage;
  late NoteKeyVault vault;
  late EncryptorService service;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('cotton_encryptor');
    await databaseFactoryFfi.setDatabasesPath(dir.path);
    final sqflite = SqfliteService();
    db = await sqflite.initialize();

    await locator.reset();
    prefs = FakePreferences();
    storage = FakeSecureStorage();
    vault = NoteKeyVault(secureStorage: storage);
    locator
      ..registerSingleton<SqfliteService>(sqflite)
      ..registerSingleton<Preferences>(prefs)
      ..registerSingleton<NoteKeyVault>(vault);
    service = EncryptorService();
  });

  tearDown(() async {
    await locator.reset();
    await db.close();
    await dir.delete(recursive: true);
  });

  EncryptBox box(EncryptedNote note, {int userId = 1}) => EncryptBox(
    algorithm: note.algorithm,
    userId: userId,
    codecrypt: 1,
    cipherText: note.box.cipherText,
    nonce: note.box.nonce,
    mac: note.box.mac.bytes,
    wrappedKey: note.wrappedKey,
  );

  Matcher fails(String code) =>
      throwsA(isA<CryptoException>().having((e) => e.code, 'code', code));

  test('throws when used before it is ready', () {
    expect(() => service.algorithm, throwsStateError);
    expect(service.isInitialized, isFalse);
  });

  test('a new installation uses XChaCha20 and stores no key', () async {
    await service.ensureInitialized();
    expect(service.algorithm.name, 'Xchacha20');
    expect(service.algorithm.secretKeyLength, 32);
    expect(prefs.store, {EncryptorService.cipherKey: 'Xchacha20'});
  });

  test('the chosen algorithm is remembered', () async {
    await service.setAlgorithm(CipherX.fromName('Chacha20'));
    final next = EncryptorService();
    await next.ensureInitialized();
    expect(next.algorithm.name, 'Chacha20');
  });

  test('cipher names survive a round trip; unknown ones are refused', () {
    for (final cipher in CipherX.ciphers) {
      expect(CipherX.fromName(cipher.name).name, cipher.name);
    }
    expect(() => CipherX.fromName('Unknown'), throwsUnsupportedError);
  });

  test('cipher names do not depend on class names', () {
    expect(_ShortenedAesGcm().name, 'AesGcm');
    expect(const _ShortenedChacha20().name, 'Chacha20');
    expect(_ShortenedXchacha20().name, 'Xchacha20');
  });

  test('a shortened name in the settings gives way to the default', () async {
    prefs.store[EncryptorService.cipherKey] = 'minified:Zd';
    final note = await service.encrypt('secret', userId: 1);
    expect(note.algorithm, 'Xchacha20');
    expect(prefs.store[EncryptorService.cipherKey], 'Xchacha20');
  });

  for (final cipher in CipherX.ciphers) {
    test('${cipher.name}: opens a note stored under a shortened name',
        () async {
      await service.setAlgorithm(cipher);
      final note = await service.encrypt('from the web', userId: 1);
      final stored = EncryptBoxDbX.fromDbMap({
        ...box(note).toDbMap(),
        'algorithm': 'minified:Zd',
      });
      expect(stored.algorithm, cipher.name);
      expect(await service.decrypt(stored), 'from the web');
    });

    test('${cipher.name}: encrypts and decrypts', () async {
      await service.setAlgorithm(cipher);
      for (final text in ['', 'hello cotton', 'Halo 🔐 世界\n' * 200]) {
        final note = await service.encrypt(text, userId: 1);
        expect(note.algorithm, cipher.name);
        expect(await service.decrypt(box(note)), text);
      }
    });

    test('${cipher.name}: opens a note with the key of an older release',
        () async {
      // Older releases used one 32-byte key, cut to the length of the cipher.
      final key = List.generate(32, (i) => i).sublist(0, cipher.secretKeyLength);
      final secret = await cipher.newSecretKeyFromBytes(key);
      final sealed = await cipher.encryptString('old', secretKey: secret);
      final old = EncryptBox(
        algorithm: cipher.name,
        userId: 1,
        codecrypt: 1,
        cipherText: sealed.cipherText,
        nonce: sealed.nonce,
        mac: sealed.mac.bytes,
        secretKey: key,
      );
      expect(await service.decrypt(old), 'old');
    });
  }

  test('every note gets a key of its own', () async {
    final keys = <String>{};
    for (var i = 0; i < 5; i++) {
      final note = await service.encrypt('same', userId: 1);
      keys.add('${await vault.unwrap(1, note.wrappedKey)}');
    }
    expect(keys, hasLength(5));
  });

  test('changed content does not open', () async {
    final note = box(await service.encrypt('secret', userId: 1));
    final cipherText = [...note.cipherText]..[0] ^= 0xFF;
    await expectLater(
      service.decrypt(note.copyWith(cipherText: cipherText)),
      fails('crypto.decrypt_failed'),
    );
  });

  test('a note does not open under another account', () async {
    final note = await service.encrypt('secret', userId: 1);
    await service.encrypt('other', userId: 2);
    await expectLater(
      service.decrypt(box(note, userId: 2)),
      fails(NoteKeyUnavailableException.errorCode),
    );
  });

  test('a lost account key is reported as such', () async {
    final note = await service.encrypt('secret', userId: 1);
    locator.unregister<NoteKeyVault>();
    locator.registerSingleton(NoteKeyVault(secureStorage: FakeSecureStorage()));
    await expectLater(
      EncryptorService().decrypt(box(note)),
      fails(NoteKeyUnavailableException.errorCode),
    );
  });

  test('nothing is encrypted when its key cannot be kept', () async {
    storage.failSaves = true;
    await expectLater(
      service.encrypt('secret', userId: 1),
      fails('crypto.encrypt_failed'),
    );
  });
}
