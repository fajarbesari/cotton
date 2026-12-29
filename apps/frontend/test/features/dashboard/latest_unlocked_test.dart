import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/dashboard/domain/models/dashboard_model.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Boxes implements EncryptBoxRepository {
  List<EncryptBox> boxes = [];
  @override
  Future<List<EncryptBox>> get(int userId) async => boxes;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cottons implements CottonRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

EncryptBox _box(int id, String algorithm, DateTime? unlocked) => EncryptBox(
  id: id,
  algorithm: algorithm,
  userId: 1,
  codecrypt: 600,
  cipherText: const [1],
  nonce: const [1],
  mac: const [1],
  latestDecryptionAt: unlocked,
);

void main() {
  test('last unlocked is the note opened last, not the newest one', () async {
    await locator.reset();
    addTearDown(locator.reset);
    final boxes = _Boxes();
    locator
      ..registerSingleton<EncryptBoxRepository>(boxes)
      ..registerSingleton<CottonRepository>(_Cottons());
    final dashboard = DashboardModel();
    final noon = DateTime(2026, 5, 1, 12);

    boxes.boxes = [_box(1, 'AesGcm', null), _box(2, 'Xchacha20', null)];
    expect(await dashboard.latest(1), isNull);

    boxes.boxes = [
      _box(1, 'AesGcm', noon.add(const Duration(minutes: 1))),
      _box(2, 'Xchacha20', noon),
      _box(3, 'AesGcm', null),
    ];
    expect((await dashboard.latest(1))?.id, 1);
  });
}
