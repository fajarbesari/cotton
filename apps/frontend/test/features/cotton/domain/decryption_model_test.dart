import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/domain/models/decryption_model.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';

class _Boxes implements EncryptBoxRepository {
  _Boxes(this.stored);
  EncryptBox stored;
  @override
  Future<EncryptBox> getById(int id) async => stored;
  @override
  Future<EncryptBox> updateById(int id, EncryptBox box) async => stored = box;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notes implements CottonRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(locator.reset);

  test('marking a note as opened keeps content a sync just replaced', () async {
    const shown = EncryptBox(
      id: 1,
      algorithm: 'AesGcm',
      userId: 1,
      codecrypt: 1,
      cipherText: [1],
      nonce: [1],
      mac: [1],
      wrappedKey: 'old key',
    );
    final boxes = _Boxes(
      shown.copyWith(cipherText: [2], wrappedKey: 'new key'),
    );
    locator
      ..registerSingleton<SecureStorage>(FakeSecureStorage())
      ..registerSingleton<EncryptBoxRepository>(boxes)
      ..registerSingleton<CottonRepository>(_Notes());
    final openedAt = DateTime.utc(2026);

    await DecryptionModel().updatedLatestDecryption(
      1,
      shown.copyWith(latestDecryptionAt: openedAt),
    );

    expect(boxes.stored.wrappedKey, 'new key');
    expect(boxes.stored.cipherText, [2]);
    expect(boxes.stored.latestDecryptionAt, openedAt);
  });
}
