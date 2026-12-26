import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/entities/lang.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/locator_service.dart';
import '../domain/models/register_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'register_controller.g.dart';
part 'register_controller.freezed.dart';

@freezed
abstract class RegisterState with _$RegisterState {
  const factory RegisterState({
    bool? isAuthenticated,
    User? user,
    @Default('') String? usernameValidation,
    @Default('') String? passwordValidation,
    @Default(true) bool isObsecure,
    bool? isLoading,
    String? error,
  }) = _RegisterState;
}

@riverpod
class RegisterController extends _$RegisterController {
  final _register = locator<RegisterModel>();

  @override
  RegisterState build() {
    return RegisterState();
  }

  Lang? get lang =>
      ref.read(currentLanguageControllerProvider.notifier).current;

  String? emailValidator(
    String? value, {
    required String empty,
    required String invalid,
  }) {
    return _register.emailValidator(value, empty, invalid);
  }

  String? passwordValidator(String? value) {
    final currentLang = lang;
    return _register.passwordValidator(
      value,
      currentLang?.emptyPasswordValidation ?? 'Password is required',
      currentLang?.charPasswordValidation ?? 'Password is too short',
    );
  }

  bool get obsecure => _register.obsecurePassword;

  void obsecureToggle() {
    final obsecure = _register.obsecureModify();

    state = state.copyWith(isObsecure: obsecure);
  }
}
