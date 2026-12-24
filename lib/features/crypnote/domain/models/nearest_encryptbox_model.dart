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
      final boxes = await getScheduled(userId);
      return boxes.isEmpty ? null : boxes.first;
    } catch (e) {
      return null;
    }
  }

  Future<List<EncryptBox>> getScheduled(int userId) async {
    try {
      final encryptBoxes = await _encryptBoxRepository.get(userId);
      final now = DateTime.now();

      final scheduled = encryptBoxes
          .where((e) {
            final scheduleAt = e.scheduleAt;
            if (scheduleAt == null || e.id == null) return false;
            // Keep active scheduled notes; expired ones are returned so UI can hard-delete with message.
            return true;
          })
          .toList()
        ..sort((a, b) {
          final aMissed = !now.isBefore(a.scheduleAt!);
          final bMissed = !now.isBefore(b.scheduleAt!);
          if (aMissed != bMissed) return aMissed ? 1 : -1;
          return a.scheduleAt!.compareTo(b.scheduleAt!);
        });

      return scheduled;
    } catch (e) {
      return [];
    }
  }

  Stream<NearestFlow> nearestFlowing(EncryptBox? encryptBox) async* {
    yield NearestFlow.fromEncryptBox(encryptBox);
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
    return fromEncryptBox(scheduleAt == null ? null : EncryptBox(
      algorithm: '',
      userId: 0,
      codecrypt: 0,
      cipherText: const [],
      nonce: const [],
      mac: const [],
      secretKey: const [],
      scheduleAt: scheduleAt,
    ));
  }

  static NearestFlow fromEncryptBox(EncryptBox? encryptBox) {
    final scheduleAt = encryptBox?.scheduleAt;
    final now = DateTime.now();

    if (scheduleAt == null) return NearestFlow.nothing;
    if (!now.isBefore(scheduleAt)) return NearestFlow.expired;
    if (now.isBefore(scheduleAt.subtract(NearestEncryptBoxModel.readyWindow))) {
      return NearestFlow.waiting;
    }
    return NearestFlow.ready;
  }
}
