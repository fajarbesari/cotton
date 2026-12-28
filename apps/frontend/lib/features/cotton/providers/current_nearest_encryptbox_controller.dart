import 'dart:async';

import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_nearest_encryptbox_controller.g.dart';
part 'current_nearest_encryptbox_controller.freezed.dart';

@freezed
abstract class NearestEncryptBoxState with _$NearestEncryptBoxState {
  const factory NearestEncryptBoxState({
    EncryptBox? encryptBox,
    DateTime? scheduleAt,
    bool? isLoading,
    String? error,
  }) = _NearestEncryptBoxState;
}

@Riverpod(keepAlive: true)
class CurrentNearestEncryptBoxController
    extends _$CurrentNearestEncryptBoxController {
  final _nearest = locator<NearestEncryptBoxModel>();

  @override
  NearestEncryptBoxState build() {
    ref.listen(currentUserControllerProvider, (_, next) {
      if (next.value?.id != null) {
        unawaited(get());
      } else if (!next.isLoading) {
        // Signed out: this outlives the session, the next user must not see it.
        state = const NearestEncryptBoxState();
      }
    });

    unawaited(get());
    return const NearestEncryptBoxState();
  }

  Future<void> get() async {
    final userId = ref.read(currentUserControllerProvider).value?.id;
    if (userId == null) return;

    final near = await _nearest.get(userId);
    if (!ref.mounted ||
        ref.read(currentUserControllerProvider).value?.id != userId) {
      return;
    }
    state = state.copyWith(encryptBox: near, scheduleAt: near?.scheduleAt);

    // Best-effort OS notification (re)schedule/cancel for nearest scheduled note.
    if (near != null) {
      final os = ref.read(osNotificationServiceProvider);
      await os.scheduleForEncryptBox(near);
      if (!ref.mounted) return;
    }

    // If expired scheduled notes were cleaned up during get(), refresh dashboard stats.
    ref.invalidate(dashboardControllerProvider);
  }

  Future<void> refresh() async => get();

  Future<void> destroy(EncryptBox encryptBox) async {
    if (encryptBox.id != null) {
      await ref.read(osNotificationServiceProvider).cancelForEncryptBoxId(encryptBox.id!);
    }
    await _nearest.destroy(encryptBox);

    state = state.copyWith(encryptBox: null, scheduleAt: null);

    ref
      ..invalidate(dashboardControllerProvider)
      ..invalidate(encryptBoxCollectionControllerProvider);
  }
}
