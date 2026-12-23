import 'package:crypnote/core/exceptions/crypnote_exception.dart';
import 'package:crypnote/core/locator_service.dart';
import 'package:crypnote/features/crypnote/domain/entities/encryptbox.dart';
import 'package:crypnote/services/encryptor_service.dart';
import 'package:crypnote/services/preferences.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePreferences implements Preferences {
  final Map<String, String> store = {};
  @override
  Future<bool> delete(String key) async { store.remove(key); return true; }
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<bool> send(String key, String value) async { store[key] = value; return true; }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('EncryptorService lifecycle', () {
    late FakePreferences prefs;

    setUp(() async {
      await locator.reset();
      prefs = FakePreferences();
      locator.registerSingleton<Preferences>(prefs);
      locator.registerLazySingleton(() => SecretKeyHelper());
      locator.registerLazySingleton(() => EncryptorService());
    });

    tearDown(() async {
      await locator.reset();
    });

    test('throws when accessing config before initialization', () {
      final service = locator<EncryptorService>();
      expect(() => service.algorithm, throwsA(isA<StateError>()));
      expect(() => service.secretKey, throwsA(isA<StateError>()));
      expect(service.isInitialized, isFalse);
    });

    test('ensureInitialized creates and persists default config', () async {
      final service = locator<EncryptorService>();

      await service.ensureInitialized();

      expect(service.isInitialized, isTrue);
      expect(service.algorithm.name, isNotEmpty);
      expect((await service.secretKey.extractBytes()).length, 32);
      expect(prefs.store[EncryptorService.cipherKey], service.algorithm.name);
      expect(prefs.store.containsKey(EncryptorService.secretKeyKey), isTrue);
    });

    test('encrypt lazy-initializes and returns secret box', () async {
      final service = locator<EncryptorService>();

      final box = await service.encrypt('hello');

      expect(service.isInitialized, isTrue);
      expect(box.cipherText, isNotEmpty);
      expect(box.nonce, isNotEmpty);
      expect(service.modifiedKey, isNotNull);
    });

    test('setAlgorithm persists config and keeps secret key initialized', () async {
      final service = locator<EncryptorService>();
      await service.ensureInitialized();
      final beforeKey = await service.secretKey.extractBytes();

      await service.setAlgorithm(CipherX.fromName('Chacha20'));

      expect(service.algorithm.name, 'Chacha20');
      expect(await service.secretKey.extractBytes(), beforeKey);
      expect(prefs.store[EncryptorService.cipherKey], 'Chacha20');
    });

    test('decrypt throws CryptoException on invalid box payload', () async {
      final service = locator<EncryptorService>();
      await service.ensureInitialized();

      final badBox = EncryptBox(
        id: 1,
        algorithm: 'AesGcm',
        userId: 1,
        codecrypt: 1,
        cipherText: const [1, 2, 3],
        nonce: const [1],
        mac: const [1],
        secretKey: const [1, 2, 3],
      );

      await expectLater(
        () => service.decrypt(badBox),
        throwsA(isA<CryptoException>().having((e) => e.code, 'code', 'crypto.decrypt_failed')),
      );
    });
  });
}
