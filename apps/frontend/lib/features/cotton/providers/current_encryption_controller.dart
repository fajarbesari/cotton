import 'dart:async';

import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../authentication/providers/current_user_controller.dart';
import '../domain/entities/cotton.dart';
import '../../../core/locator_service.dart';
import '../domain/models/encryption_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_encryption_controller.g.dart';
part 'current_encryption_controller.freezed.dart';

@freezed
abstract class EncryptionState with _$EncryptionState {
  const factory EncryptionState({
    User? user,
    EncryptBox? encryptBox,
    ImportanceLevel? importanceLevel,
    bool? isLoading,
    String? error,
  }) = _EncryptionState;
}

@Riverpod(keepAlive: true)
class CurrentEncryptionController extends _$CurrentEncryptionController {
  final _encryption = locator<EncryptionModel>();

  @override
  EncryptionState build() {
    final user = ref.watch(currentUserControllerProvider).value;
    return EncryptionState(user: user);
  }

  Future<EncryptBox?> encryption(
    Cotton cotton,
    DateTime? scheduleAt, {
    bool reminderEnabled = true,
  }) async {
    try {
      state = state.copyWith(isLoading: true, error: null);
      final user = ref.read(currentUserControllerProvider).value ?? state.user;

      if (user == null || user.id == null) {
        state = state.copyWith(
          error: 'Authenticated User Required !',
          isLoading: false,
        );
        return null;
      }
      await Future.delayed(Duration(seconds: 3));

      final encryption = await _encryption.encryption(
        cotton,
        scheduleAt,
        reminderEnabled: reminderEnabled,
      );
      state = state.copyWith(
        encryptBox: encryption,
        isLoading: false,
        user: user,
      );

      // Best-effort OS local notification schedule.
      final created = encryption;
      if (created != null && created.id != null && created.scheduleAt != null) {
        unawaited(
          ref.read(osNotificationServiceProvider).scheduleForEncryptBox(created),
        );
      }

      ref
        ..invalidate(dashboardControllerProvider)
        ..invalidate(encryptBoxCollectionControllerProvider)
        ..invalidate(currentNearestEncryptBoxControllerProvider);
      ref.read(cottonSyncServiceProvider).scheduleSync();
      return encryption;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return null;
    }
  }

  ImportanceLevel get importanceLevel => _encryption.importanceLevel;
  set importanceLevel(ImportanceLevel updated) {
    state = state.copyWith(importanceLevel: updated);
  }

  String get selectedSchedule => _encryption.selectedItemSchedule;
}
