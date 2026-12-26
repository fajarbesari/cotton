import 'dart:async';

import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/features/authentication/presentation/widgets/auth_text_link.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RegisterNavigatorButton extends ConsumerWidget {
  const RegisterNavigatorButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void navigateRegister() {
      // Both forms share their fields. The email may come along, but a hidden
      // password that just failed must not end up on the new account.
      final lang = ref.read(currentLanguageControllerProvider);
      ref
          .read(textEditingControllerProvider(label: lang?.password ?? ''))
          .clear();
      unawaited(context.push('/register'));
    }

    return AuthTextLink(
      label: l10n?.registerNow ?? "Don't have an account? Sign up",
      onPressed: navigateRegister,
    );
  }
}
