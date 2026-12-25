import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LoginButton extends ConsumerWidget {
  const LoginButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);

    final username = ref.watch(
      textEditingControllerProvider(label: lang?.username ?? ''),
    );
    final password = ref.watch(
      textEditingControllerProvider(label: lang?.password ?? ''),
    );

    final state = ref.watch(authStateControllerProvider);

    Future<void> onLogin() async {
      final name = username.text.trim();
      final pass = password.text;
      if (name.isEmpty || pass.isEmpty) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(l10n?.loginErrorInvalid ?? "Username or password doesn't match.")),
        );
        return;
      }
      ref.read(authStateControllerProvider.notifier).clearError();
      final loginModel = Login(username: name, password: pass);
      await ref.read(authStateControllerProvider.notifier).login(loginModel);
      final err = ref.read(authStateControllerProvider).error;
      if (err == null) {
        username.clear();
        password.clear();
      }
    }

    return CottonButton(
      label: l10n?.loginbutton ?? 'Sign in',
      icon: Icons.login_rounded,
      expand: true,
      isLoading: state.isLoading == true,
      onPressed: state.isLoading == true ? null : () { onLogin(); },
    );
  }
}
