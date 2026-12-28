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
import '../../../services/note_key_vault.dart';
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

    /// The note cannot be opened because its key is gone from this device.
    @Default(false) bool isKeyMissing,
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
    state = state.copyWith(
      isLoading: true,
      isPinValid: false,
      error: null,
      isKeyMissing: false,
    );

    // Leaving the screen resets this provider. `ref` then already belongs to the
    // next note, so hold on to the one of this note to notice that.
    final session = ref;
    final notifications = ref.read(osNotificationServiceProvider);
    final sync = ref.read(cottonSyncServiceProvider);

    await Future.delayed(Duration(seconds: 3));
    // Left before anything was shown: a scheduled note must not be erased.
    if (!session.mounted) return;

    final EncryptBox latestDecryption;
    final Cotton decrypted;
    try {
      // Decrypt first, so a note that fails to open is not marked as opened.
      decrypted = await _decryption.decryptById(encryptBox.id!);
      final opened = await _decryption.updatedLatestDecryption(
        encryptBox.id!,
        encryptBox.copyWith(latestDecryptionAt: DateTime.now()),
      );

      if (opened.scheduleAt == null) {
        latestDecryption = opened;
      } else {
        // Scheduled notes are erased once decrypted. Two-phase: tombstone +
        // enqueue durable outbox atomically. Sync drains the outbox and purges
        // the local row only after server ACK.
        await notifications.cancelForEncryptBoxId(encryptBox.id!);
        final tombstoned = await _decryption.tombstoneAndEnqueueDestroy(
          encryptBox.id!,
        );
        latestDecryption = tombstoned ?? opened;
        // Not awaited: offline, the note would only show after the request
        // timed out.
        unawaited(sync.syncNowAuto().then((_) {}, onError: (_) {}));
      }
    } catch (e) {
      if (session.mounted) {
        state = state.copyWith(
          isLoading: false,
          error: e.toString(),
          isKeyMissing: e is NoteKeyUnavailableException,
        );
      }
      return;
    }

    if (session.mounted) {
      state = state.copyWith(
        encryptBox: latestDecryption,
        decryptedCotton: decrypted,
        isLoading: false,
      );
    }

    // The lists change even when the screen was left meanwhile.
    if (!ref.mounted) return;

    ref
      ..invalidate(dashboardControllerProvider)
      ..invalidate(encryptBoxCollectionControllerProvider)
      ..invalidate(currentNearestEncryptBoxControllerProvider);
    sync.scheduleSync();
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


