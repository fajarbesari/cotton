import 'dart:developer';

import 'package:crypnote/features/crypnote/domain/entities/encryptbox.dart';
import 'package:crypnote/core/locator_service.dart';
import 'package:crypnote/repositories/encryptbox_repository.dart';

class NearestEncryptBoxModel {
  final _encryptBoxRepository = locator<EncryptBoxRepository>();

  /// Scheduled notes become decryptable when this much time remains.
  static const readyWindow = Duration(minutes: 5);

  Future<EncryptBox?> get(int userId) async {
    try {
      final encryptBoxes = await _encryptBoxRepository.get(userId);
      final now = DateTime.now();

      // Hard-erase expired scheduled notes (time is up) so they never go to recycle.
      final expired = encryptBoxes.where((e) {
        final scheduleAt = e.scheduleAt;
        return scheduleAt != null && !now.isBefore(scheduleAt);
      }).toList();
      for (final item in expired) {
        if (item.id != null) {
          await _encryptBoxRepository.destroyById(item.id!);
        }
      }

      final scheduled = encryptBoxes
          .where((e) =>
              e.scheduleAt != null &&
              now.isBefore(e.scheduleAt!) &&
              e.id != null)
          .toList()
        ..sort((a, b) => a.scheduleAt!.compareTo(b.scheduleAt!));

      return scheduled.isEmpty ? null : scheduled.first;
    } catch (e) {
      return null;
    }
  }

  Stream<NearestFlow> nearestFlowing(EncryptBox? encryptBox) async* {
    yield NearestFlow.fromScheduleAt(encryptBox?.scheduleAt);
  }

  Future<void> destroy(EncryptBox encryptBox) async {
    if (encryptBox.id == null) return;
    final destroyed = await _encryptBoxRepository.destroyById(encryptBox.id!);
    log(destroyed.toString());
  }
}

enum NearestFlow {
  nothing,
  waiting,
  ready,
  expired;

  const NearestFlow();

  static NearestFlow fromScheduleAt(DateTime? scheduleAt) {
    final now = DateTime.now();

    if (scheduleAt == null) return NearestFlow.nothing;
    if (!now.isBefore(scheduleAt)) return NearestFlow.expired;
    if (now.isBefore(scheduleAt.subtract(NearestEncryptBoxModel.readyWindow))) {
      return NearestFlow.waiting;
    }
    return NearestFlow.ready;
  }
}
