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

    final data = await _collection.recycle(userId);
    if (!ref.mounted) return;
    state = data;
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
    // Two-phase: tombstone + enqueue durable outbox atomically, then best-effort
    // sync. Physical purge happens only after server ACK (sync service).
    // Offline-safe: outbox keeps the tombstone until it is accepted.
    await _collection.destroyById(id);

    // Optimistic removal from recycle UI; DB row remains as tombstoned until purged.
    state = state.where((e) => e.id != id).toList();

    ref
      ..invalidate(dashboardControllerProvider)
      ..invalidateSelf();

    unawaited(ref.read(cottonSyncServiceProvider).syncNowAuto());
  }
}
