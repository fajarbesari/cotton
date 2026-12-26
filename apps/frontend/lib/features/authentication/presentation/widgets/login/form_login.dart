import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/presentation/widgets/login/login_button.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';

import '../../../../../core/providers/text_editing_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class FormLogin extends HookConsumerWidget {
  const FormLogin({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    final usernameController = ref.watch(
      textEditingControllerProvider(label: lang?.username ?? ''),
    );
    final passwordController = ref.watch(
      textEditingControllerProvider(label: lang?.password ?? ''),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonTextField(
          controller: usernameController,
          label: l10n?.emailLabel ?? 'Email',
          hintText: l10n?.emailHint ?? 'name@example.com',
          prefixIcon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          // Not checked for being an email: some older accounts sign in with a
          // plain username.
          validator: (value) => (value ?? '').trim().isEmpty
              ? l10n?.emailEmptyValidation ?? "Email can't be empty."
              : null,
        ),
        const SizedBox(height: 16),
        CottonTextField(
          controller: passwordController,
          label: l10n?.password ?? 'Password',
          hintText: l10n?.loginPasswordHint ?? 'Enter your password',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: true,
          enablePasswordToggle: true,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          validator: (value) => (value ?? '').isEmpty
              ? l10n?.emptyPasswordValidation ?? "Password can't be empty."
              : null,
          onSubmitted: (_) => submitLogin(context, ref),
        ),
      ],
    );
  }
}
