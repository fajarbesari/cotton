import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Registers with what is in the surrounding [Form].
Future<void> submitRegistration(BuildContext context, WidgetRef ref) async {
  if (ref.read(authStateControllerProvider).isLoading) return;
  ref.read(authStateControllerProvider.notifier).clearError();
  if (!Form.of(context).validate()) return;

  final lang = ref.read(currentLanguageControllerProvider);
  final username = ref.read(
    textEditingControllerProvider(label: lang?.username ?? ''),
  );
  final password = ref.read(
    textEditingControllerProvider(label: lang?.password ?? ''),
  );

  final login = Login(username: username.text.trim(), password: password.text);

  await ref.read(authStateControllerProvider.notifier).register(login);
}

class RegisterButton extends ConsumerWidget {
  const RegisterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final authState = ref.watch(authStateControllerProvider);

    return CottonButton(
      label: l10n?.registerbutton ?? 'Create account',
      icon: Icons.person_add_alt_1_rounded,
      expand: true,
      isLoading: authState.isLoading,
      onPressed: authState.isLoading
          ? null
          : () => submitRegistration(context, ref),
    );
  }
}
