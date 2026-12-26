import 'package:cotton/core/controllers/current_language_controller.dart';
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
          label: l10n?.loginIdentifierLabel ?? 'Email or username',
          hintText: l10n?.loginIdentifierHint ?? 'Enter your email or username',
          prefixIcon: Icons.person_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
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
        ),
      ],
    );
  }
}
