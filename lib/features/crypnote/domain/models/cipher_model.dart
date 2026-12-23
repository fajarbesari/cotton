import 'package:cryptography/cryptography.dart';

import '../../../../core/locator_service.dart';
import '../../../../services/encryptor_service.dart';

class CipherModel {
  final EncryptorService _encryptorService = locator<EncryptorService>();

  String get cipherKey => EncryptorService.cipherKey;
  String get secretKeyKey => EncryptorService.secretKeyKey;

  List<String> get names => _encryptorService.ciphers.map((e) => e.name).toList();

  Cipher get algorithm => _encryptorService.algorithm;
  SecretKey? get secretKey => _encryptorService.secretKey;

  Future<void> ensureInitialized() => _encryptorService.ensureInitialized();

  Future<Cipher> changeAlgorithm(String name) async {
    final algorithm = CipherX.fromName(name);
    await _encryptorService.setAlgorithm(algorithm);
    return algorithm;
  }

  Future<SecretKey> genererateSecretKey() => generateSecretKey();

  Future<SecretKey> generateSecretKey() async {
    final updatedSecretKey = await _encryptorService.secretKeyHelper.createSecretKey();
    await _encryptorService.setSecretKey(updatedSecretKey);
    return updatedSecretKey;
  }
}
