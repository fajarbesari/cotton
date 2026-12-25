import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/providers/register_controller.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RegisterButton extends ConsumerWidget {
  const RegisterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    final authState = ref.watch(authStateControllerProvider);

    final username = ref.watch(
      textEditingControllerProvider(label: lang?.username ?? ''),
    );
    final password = ref.watch(
      textEditingControllerProvider(label: lang?.password ?? ''),
    );

    Future<void> onRegister() async {
      ref.read(authStateControllerProvider.notifier).clearError();
      final registerNotifier = ref.read(registerControllerProvider.notifier);
      final usernameError = registerNotifier.usernameValidator(username.text);
      final passwordError = registerNotifier.passwordValidator(password.text);
      if (usernameError != null || passwordError != null) return;

      final login = Login(
        username: username.text.trim(),
        password: password.text,
      );

      await ref.read(authStateControllerProvider.notifier).register(login);
    }

    return CottonButton(
      label: l10n?.registerbutton ?? 'Create account',
      icon: Icons.person_add_alt_1_rounded,
      expand: true,
      isLoading: authState.isLoading,
      onPressed: authState.isLoading ? null : () { onRegister(); },
    );
  }
}
