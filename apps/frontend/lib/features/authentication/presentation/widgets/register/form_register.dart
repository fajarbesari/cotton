import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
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
    final notifier = ref.read(registerControllerProvider.notifier);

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
          label: l10n?.username ?? 'Username',
          hintText: l10n?.registerUsernameHint ?? 'Choose a username',
          helperText: l10n?.registerUsernameHelper ?? 'At least 3 characters.',
          prefixIcon: Icons.person_outline_rounded,
          textInputAction: TextInputAction.next,
          validator: (value) => notifier.usernameValidator(value),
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
          validator: (value) => notifier.passwordValidator(value),
        ),
      ],
    );
  }
}
