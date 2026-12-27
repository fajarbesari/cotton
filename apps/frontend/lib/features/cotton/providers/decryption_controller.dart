import 'dart:async';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/authentication/domain/entities/pin.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../authentication/providers/current_user_controller.dart';
import '../domain/entities/encryptbox.dart';
import '../../../core/locator_service.dart';
import '../domain/models/decryption_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'decryption_controller.g.dart';
part 'decryption_controller.freezed.dart';

@freezed
abstract class DecryptionState with _$DecryptionState {
  const factory DecryptionState({
    EncryptBox? encryptBox,
    Cotton? decryptedCotton,
    Pin? pin,
    bool? isPinValid,
    bool? isLoading,
    String? error,
  }) = _DecryptionState;
}

@riverpod
class DecryptionController extends _$DecryptionController {
  final _decryption = locator<DecryptionModel>();

  @override
  DecryptionState build() {
    final pin = ref.watch(currentUserControllerProvider).value?.pin;

    return DecryptionState(pin: pin);
  }

  Future<void> pinValidation(String? pin) async {
    final user = ref.read(currentUserControllerProvider).value;
    if (user == null) {
      state = state.copyWith(isPinValid: false, error: 'User not loaded');
      return;
    }

    final valid = await _decryption.pinValidation(pin, user);
    state = state.copyWith(isPinValid: valid, isLoading: false);
  }

  String? pinValidator(String? value) {
    if (value == null || value.isEmpty) return '';
    if (value.length < 7) return '';
    return null;
  }

  Future<void> decryption(EncryptBox encryptBox) async {
    state = state.copyWith(isLoading: true, isPinValid: false);

    await Future.delayed(Duration(seconds: 3));

    var latestDecryption = await _decryption.updatedLatestDecryption(
      encryptBox.id!,
      encryptBox.copyWith(latestDecryptionAt: DateTime.now()),
    );
    final decrypted = await _decryption.decryptById(latestDecryption.id!);

    // Scheduled notes are erased once decrypted (tombstone synced, then removed locally).
    if (latestDecryption.scheduleAt != null && latestDecryption.id != null) {
      await ref.read(osNotificationServiceProvider).cancelForEncryptBoxId(latestDecryption.id!);
      // Two-phase: tombstone + enqueue durable outbox atomically. Sync drains
      // the outbox and purges the local row only after server ACK.
      final tombstoned = await _decryption.tombstoneAndEnqueueDestroy(latestDecryption.id!);
      try {
        await ref.read(cottonSyncServiceProvider).syncNowAuto();
      } catch (_) {}
      if (tombstoned != null) {
        latestDecryption = tombstoned;
      }
    }

    if (!ref.mounted) return;

    state = state.copyWith(
      encryptBox: latestDecryption,
      decryptedCotton: decrypted,
      isLoading: false,
    );

    ref
      ..invalidate(dashboardControllerProvider)
      ..invalidate(encryptBoxCollectionControllerProvider)
      ..invalidate(currentNearestEncryptBoxControllerProvider);
    ref.read(cottonSyncServiceProvider).scheduleSync();
  }

  Future<void> updatedCompleted(bool completed) async {
    final encryptBox = state.encryptBox;
    final currentcotton = state.decryptedCotton;

    if (currentcotton == null) return;
    if (encryptBox == null) return;

    final updatedcotton = currentcotton.copyWith(isCompleted: completed);

    final updatedEncryptBox = await _decryption.updatedCompletation(
      encryptBox.id!,
      updatedcotton,
    );

    state = state.copyWith(
      decryptedCotton: updatedcotton,
      encryptBox: updatedEncryptBox,
    );
    ref.read(cottonSyncServiceProvider).scheduleSync();
  }
}


