import 'package:cotton/repositories/cotton_repository.dart';
import '../../../../core/locator_service.dart';
import '../entities/cotton.dart';
import '../entities/encryptbox.dart';

class EncryptionModel {
  final _cottonRepository = locator<CottonRepository>();

  Future<EncryptBox?> encryption(
    Cotton cotton,
    DateTime? scheduleAt, {
    bool reminderEnabled = true,
  }) async {
    return await _cottonRepository.encryption(
      cotton,
      scheduleAt,
      reminderEnabled: reminderEnabled,
    );
  }

  ImportanceLevel get importanceLevel => ImportanceLevel.levelFour;

  String get selectedItemSchedule => 'selectedSchedule';
}
