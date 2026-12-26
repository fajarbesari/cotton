import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Signs in with what is in the surrounding [Form].
Future<void> submitLogin(BuildContext context, WidgetRef ref) async {
  if (ref.read(authStateControllerProvider).isLoading) return;
  if (!Form.of(context).validate()) return;

  final lang = ref.read(currentLanguageControllerProvider);
  final username = ref.read(
    textEditingControllerProvider(label: lang?.username ?? ''),
  );
  final password = ref.read(
    textEditingControllerProvider(label: lang?.password ?? ''),
  );

  ref.read(authStateControllerProvider.notifier).clearError();
  final loginModel = Login(
    username: username.text.trim(),
    password: password.text,
  );
  await ref.read(authStateControllerProvider.notifier).login(loginModel);
  if (!context.mounted) return;
  final err = ref.read(authStateControllerProvider).error;
  if (err == null) {
    username.clear();
    password.clear();
  }
}

class LoginButton extends ConsumerWidget {
  const LoginButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authStateControllerProvider);

    return CottonButton(
      label: l10n?.loginbutton ?? 'Sign in',
      icon: Icons.login_rounded,
      expand: true,
      isLoading: state.isLoading,
      onPressed: state.isLoading ? null : () => submitLogin(context, ref),
    );
  }
}
