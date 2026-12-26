import '../../../../core/utils/email.dart';

class RegisterModel {
  String? emailValidator(String? value, String empty, String invalid) {
    if (value == null || value.trim().isEmpty) return empty;
    return normalizeEmail(value) == null ? invalid : null;
  }

  final int _passwordLength = 8;
  String? passwordValidator(String? value, String empty, String char) {
    if (value == null || value.isEmpty) {
      return empty;
    }
    if (value.length < _passwordLength) {
      return char;
    }
    return null;
  }

  bool obsecurePassword = true;
  bool obsecureModify() => obsecurePassword = !obsecurePassword;
}
