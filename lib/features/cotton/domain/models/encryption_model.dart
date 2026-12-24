import 'package:cotton/repositories/cotton_repository.dart';
import '../../../../core/locator_service.dart';
import '../entities/cotton.dart';
import '../entities/encryptbox.dart';

class EncryptionModel {
  final _cottonRepository = locator<cottonRepository>();

  Future<EncryptBox?> encryption(
    cotton cotton,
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
