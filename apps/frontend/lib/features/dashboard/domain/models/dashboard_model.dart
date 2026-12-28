import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import '../../../../core/locator_service.dart';

class DashboardModel {
  final cottonsRepository = locator<CottonRepository>();
  final _encryptBoxRepository = locator<EncryptBoxRepository>();

  Future<int> total(int userId) async {
    final encryptBoxes = await _encryptBoxRepository.get(userId);

    return encryptBoxes.length;
  }

  Future<int> waiting(int userId) async {
    final encryptBoxes = await _encryptBoxRepository.get(userId);

    return encryptBoxes
        .where(
          (e) => e.scheduleAt != null && e.scheduleAt!.isAfter(DateTime.now()),
        )
        .toList()
        .length;
  }

  Future<int> deleted(int userId) async {
    final encryptBoxes = await _encryptBoxRepository.recycle(userId);

    return encryptBoxes.length;
  }

  Future<int> importance(int userId) async {
    final cottons = await cottonsRepository.getById(userId);

    return cottons
        .where(
          (e) =>
              e.importanceLevel == ImportanceLevel.levelThree ||
              e.importanceLevel == ImportanceLevel.levelFour,
        )
        .toList()
        .length;
  }

  Future<EncryptBox?> latest(int userId) async {
    final encryptBoxes = await _encryptBoxRepository.get(userId);
    for (final box in encryptBoxes.reversed) {
      if (box.latestDecryptionAt != null) return box;
    }
    return null;
  }
}
