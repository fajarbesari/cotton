import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/register_button.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import '../../../providers/register_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class FormRegister extends HookConsumerWidget {
  const FormRegister({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    final notifier = ref.watch(registerControllerProvider.notifier);

    final username = ref.watch(
      textEditingControllerProvider(label: lang?.username ?? ''),
    );
    final password = ref.watch(
      textEditingControllerProvider(label: lang?.password ?? ''),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonTextField(
          controller: username,
          label: l10n?.emailLabel ?? 'Email',
          hintText: l10n?.emailHint ?? 'name@example.com',
          helperText: l10n?.emailHelper ?? "You'll use it to sign in on any device.",
          prefixIcon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          validator: (value) => notifier.emailValidator(
            value,
            empty: l10n?.emailEmptyValidation ?? "Email can't be empty.",
            invalid: l10n?.emailInvalidValidation ??
                'Enter a valid email address, like name@example.com.',
          ),
        ),
        const SizedBox(height: 16),
        CottonTextField(
          controller: password,
          label: l10n?.password ?? 'Password',
          hintText: l10n?.registerPasswordHint ?? 'Create a password',
          helperText: l10n?.registerPasswordHelper ?? 'At least 8 characters. Use something you can remember.',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: true,
          enablePasswordToggle: true,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          validator: (value) => switch (notifier.passwordValidator(value)) {
            null => null,
            _ when value == null || value.isEmpty =>
              l10n?.emptyPasswordValidation ?? "Password can't be empty.",
            _ =>
              l10n?.charPasswordValidation ??
                  'Password must be at least 8 characters.',
          },
          onSubmitted: (_) => submitRegistration(context, ref),
        ),
      ],
    );
  }
}
