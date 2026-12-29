import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import '../../../authentication/domain/entities/user.dart';
import '../../../../services/secure_storage.dart';
import '../../../../core/utils/tokenize.dart';
import '../../../../core/locator_service.dart';
import '../entities/cotton.dart';
import '../entities/encryptbox.dart';

class DecryptionModel {
  // final _lang = locator<LanguageModel>();
  final _secureStorage = locator<SecureStorage>();
  final _encryptBoxRepository = locator<EncryptBoxRepository>();
  final _cottonRepository = locator<CottonRepository>();

  // User get user => _user.user;

  Future<Cotton> decryptById(int encryptBoxId) async {
    return _encryptBoxRepository.decryptById(encryptBoxId);
  }

  Future<EncryptBox> takeEncryptBoxId(int id) async {
    return await _encryptBoxRepository.getById(id);
  }

  Future<EncryptBox> updatedLatestDecryption(
    int encryptBoxId,
    EncryptBox updatedEncryptBox,
  ) async {
    // The caller's copy may be older than the stored note, so take only the
    // date from it. Content and key stay as they are now.
    final current = await _encryptBoxRepository.getById(encryptBoxId);
    return _encryptBoxRepository.updateById(
      encryptBoxId,
      current.copyWith(
        latestDecryptionAt: updatedEncryptBox.latestDecryptionAt,
      ),
    );
  }

  Future<EncryptBox> updatedCompletation(
    int encryptBoxId,
    Cotton updatedcotton,
  ) async {
    return _cottonRepository.updateById(encryptBoxId, updatedcotton);
  }

  Future<void> destroyById(int id) async {
    await _encryptBoxRepository.destroyById(id);
  }

  Future<EncryptBox?> tombstoneAndEnqueueDestroy(int id) async {
    return _encryptBoxRepository.tombstoneAndEnqueueDestroy(id);
  }

  Future<bool> pinValidation(String? pin, User user) async {
    // fetch current user pin
    final pinPersist = user.pin?.pin;

    if (pinPersist == null || pinPersist.isEmpty) {
      return false;
    }

    // read token pin from secure storage
    final pinToken = await _secureStorage.read(pinPersist);

    if (pinToken == null || pinToken.isEmpty || pinPersist != pinToken) {
      return false;
    }

    if (pin == null || pin.isEmpty) {
      return false;
    }
    final key = await Tokenize.generate(pinToken);

    final pinPlain = await _secureStorage.read(key);

    // compare with user input
    if (pinPlain != pin) {
      return false;
    }

    return true;
  }
}
