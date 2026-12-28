import 'package:cryptography/cryptography.dart';

import '../../../../core/locator_service.dart';
import '../../../../services/encryptor_service.dart';
import '../../../../services/note_key_vault.dart';
import '../../../../services/sqflite_service.dart';

class CipherModel {
  final EncryptorService _encryptorService = locator<EncryptorService>();
  final NoteKeyVault _vault = locator<NoteKeyVault>();
  final SqfliteService _sqfliteService = locator<SqfliteService>();

  List<String> get names => _encryptorService.ciphers.map((e) => e.name).toList();

  Future<Cipher> currentAlgorithm() async {
    await _encryptorService.ensureInitialized();
    return _encryptorService.algorithm;
  }

  Future<Cipher> changeAlgorithm(String name) async {
    final algorithm = CipherX.fromName(name);
    await _encryptorService.setAlgorithm(algorithm);
    return algorithm;
  }

  Future<String> keyFingerprint(int userId) async =>
      _vault.fingerprint(await _sqfliteService.initialize(), userId);

  /// Replaces the account key and returns the fingerprint of the new one.
  Future<String> generateSecretKey(int userId) async {
    await _vault.rotate(await _sqfliteService.initialize(), userId);
    return keyFingerprint(userId);
  }
}
