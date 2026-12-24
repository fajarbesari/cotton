import 'dart:async';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/models/encryptbox_collection_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'elapsed_vault_controller.g.dart';

@riverpod
class ElapsedVaultController extends _$ElapsedVaultController {
  final _collection = locator<EncryptBoxCollectionModel>();

  @override
  List<EncryptBox> build() {
    unawaited(get());
    return [];
  }

  Future<void> get() async {
    final userId = ref.watch(currentUserControllerProvider).value?.id;

    if (userId != null) {
      final encryptBoxes = await _collection.get(userId);

      state = encryptBoxes
          .where(
            (e) =>
                e.scheduleAt != null && e.scheduleAt!.isBefore(DateTime.now()),
          )
          .toList();
    }
  }
}
