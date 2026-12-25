import 'dart:async';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/models/encryptbox_collection_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'recycle_encryptbox_controller.g.dart';

@riverpod
class RecycleEncryptBoxController extends _$RecycleEncryptBoxController {
  final _collection = locator<EncryptBoxCollectionModel>();

  @override
  List<EncryptBox> build() {
    ref.listen(currentUserControllerProvider, (_, next) {
      if (next.value?.id != null) {
        unawaited(get());
      }
    });
    unawaited(get());
    return [];
  }

  Future<void> get() async {
    final userId = ref.read(currentUserControllerProvider).value?.id;
    if (userId == null) return;

    state = await _collection.recycle(userId);
  }

  Future<void> restoreById(int id) async {
    await _collection.restoreById(id);

    ref
      ..invalidate(encryptBoxCollectionControllerProvider)
      ..invalidate(dashboardControllerProvider)
      ..invalidate(currentNearestEncryptBoxControllerProvider)
      ..invalidateSelf();
    ref.read(cottonSyncServiceProvider).scheduleSync();
  }

  Future<void> destroyById(int id) async {
    // Hard delete removes local row; remote tombstone cannot be derived after delete.
    // Best-effort: sync pending changes before local destroy (soft-deletes should be used normally).
    try {
      await ref.read(cottonSyncServiceProvider).syncNowAuto();
    } catch (_) {}
    final deletedId = await _collection.destroyById(id);

    state = state.where((e) => e.id != deletedId).toList();

    ref
      ..invalidate(dashboardControllerProvider)
      ..invalidateSelf();
  }
}
