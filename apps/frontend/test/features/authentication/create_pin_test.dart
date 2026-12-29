import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/pin.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/models/decryption_model.dart';
import 'package:cotton/features/cotton/providers/decryption_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _Sync implements CottonSyncService {
  final changed = <(int, String)>[];
  @override
  Future<void> settingChanged(int userId, String name) async =>
      changed.add((userId, name));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserModel {
  @override
  Future<User> createPin(String pin, User user) async =>
      user.copyWith(pin: Pin(pin: pin));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Validator implements ValidatorUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Decryption implements DecryptionModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a PIN can be created while a note is waiting to be opened', () async {
    await locator.reset();
    addTearDown(locator.reset);
    locator
      ..registerSingleton<UserModel>(_Users())
      ..registerSingleton<ValidatorUseCase>(_Validator())
      ..registerSingleton<DecryptionModel>(_Decryption());
    final sync = _Sync();
    final container = ProviderContainer(
      overrides: [
        cottonSyncServiceProvider.overrideWithValue(sync),
        currentUserControllerProvider.overrideWithBuild(
          (_, _) =>
              const User(id: 1, login: Login(username: 'a@b.co', password: 'x')),
        ),
      ],
    );
    addTearDown(container.dispose);
    // The list of notes keeps this alive, and it follows the user's PIN.
    container.listen(decryptionControllerProvider, (_, _) {});
    await container.read(currentUserControllerProvider.future);

    await container
        .read(currentUserControllerProvider.notifier)
        .createPin('1234567');

    expect(container.read(decryptionControllerProvider).pin?.pin, '1234567');
    expect(sync.changed, [(1, 'pin')], reason: 'other devices need it too');
  });
}
