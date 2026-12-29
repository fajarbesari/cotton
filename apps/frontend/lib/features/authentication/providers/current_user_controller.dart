import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/entities/lang.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/profile/domain/synced_settings.dart';
import 'auth_controller.dart';
import '../domain/entities/user.dart';
import '../../../core/locator_service.dart';
import '../domain/models/user_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_user_controller.g.dart';

@riverpod
class CurrentUserController extends _$CurrentUserController {
  final _user = locator<UserModel>();
  final _validator = locator<ValidatorUseCase>();

  @override
  Future<User?> build() async {
    final userId = ref.watch(authStateControllerProvider).user?.id;

    if (userId == null) return null;

    final currentUser = await _user.getById(userId);

    return currentUser;
  }

  CottonSyncService get _sync => ref.read(cottonSyncServiceProvider);

  String get pinId => 'pin-id';

  Lang? get lang =>
      ref.read(currentLanguageControllerProvider.notifier).current;

  String? pinValidator(String? value) {
    return _validator.pinValidator(value);
  }

  Future<void> createPin(String pin) async {
    final current = state.value;
    if (current == null) return;

    final sync = _sync;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final updated = await _user.createPin(pin, current);
      await sync.settingChanged(current.id!, PinSetting.id);
      return updated;
    });
  }
}
