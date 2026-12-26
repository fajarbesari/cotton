import 'dart:async';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/providers/recycle_encryptbox_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../core/locator_service.dart';
import '../domain/models/encryptbox_collection_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'encryptbox_collection_controller.g.dart';
part 'encryptbox_collection_controller.freezed.dart';

@freezed
abstract class EncryptBoxCollectionState with _$EncryptBoxCollectionState {
  const factory EncryptBoxCollectionState({
    List<EncryptBox>? encryptBoxCollection,
    EncryptBox? encryptBox,
    bool? isPinValid,
    bool? isLoading,
    String? error,
  }) = _EncryptBoxCollectionState;
}

@riverpod
class EncryptBoxCollectionController extends _$EncryptBoxCollectionController {
  final _collection = locator<EncryptBoxCollectionModel>();

  @override
  EncryptBoxCollectionState build() {
    ref.listen(currentUserControllerProvider, (_, next) {
      if (next.value?.id != null) {
        unawaited(get());
      }
    });
    unawaited(get());
    return const EncryptBoxCollectionState();
  }

  Future<void> get() async {
    final userId = ref.read(currentUserControllerProvider).value?.id;
    if (userId == null) return;

    final data = await _collection.get(userId);
    if (!ref.mounted) return;
    state = state.copyWith(encryptBoxCollection: data);
  }

  Future<void> deleteById(int id) async {
    await _collection.deleteById(id);
    ref
      ..invalidate(recycleEncryptBoxControllerProvider)
      ..invalidate(dashboardControllerProvider)
      ..invalidateSelf();
    ref.read(cottonSyncServiceProvider).scheduleSync();
  }
}
