import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/entities/lang.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/profile/domain/synced_settings.dart';
import 'auth_controller.dart';
import '../domain/entities/user.dart';
import '../../../core/exceptions/cotton_exception.dart';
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
  String get usernameId => 'username-id';
  String get firstnameId => 'firstname-id';
  String get lastnameId => 'lastname-id';

  Lang? get lang =>
      ref.read(currentLanguageControllerProvider.notifier).current;

  String? usernameValidator(String? value) {
    final currentLang = lang;
    return _user.usernameValidator(
      value,
      currentLang?.emptyUsernameValidation ?? 'Username cannot be empty',
      currentLang?.charUsernameValidation ??
          'Username must be at least 5 characters',
    );
  }

  String? pinValidator(String? value) {
    return _validator.pinValidator(value);
  }

  Future<void> modifyUsername(String username) async {
    final current = state.value;
    if (current?.id == null) {
      throw CottonException('Could not modify username');
    }
    await _modify(current!, () => _user.modifyUsername(current.id!, username));
  }

  Future<void> modifyName({String? firstname, String? lastname}) async {
    final sync = _sync;
    final current = state.value;
    if (current?.id == null) {
      throw CottonException('Could not modify name');
    }

    await _modify(
      current!,
      () => _user.modifyName(
        id: current.id!,
        firstname: firstname ?? current.firstname,
        lastname: lastname ?? current.lastname,
      ),
    );
    await sync.settingChanged(current.id!, NameSetting.id);
  }

  /// Saves a change. When that fails the caller is told, and the user stays as
  /// it was.
  Future<void> _modify(User current, Future<User> Function() save) async {
    state = const AsyncValue.loading();
    try {
      final updated = await save();
      if (ref.mounted) state = AsyncValue.data(updated);
    } catch (e) {
      if (ref.mounted) state = AsyncValue.data(current);
      throw CottonException('Could not modify user');
    }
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
