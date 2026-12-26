import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/headline_register.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/register_button.dart';
import 'package:cotton_ui/cotton_ui.dart';

import '../../providers/auth_controller.dart';
import '../../../../core/utils/extensions_build_context.dart';
import '../utils/auth_error_text.dart';
import '../widgets/register/form_register.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RegisterScreen extends HookConsumerWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    useEffect(() {
      unawaited(
        Future.microtask(
          () => ref.read(authStateControllerProvider.notifier).clearError(),
        ),
      );
      return null;
    }, const []);
    final authState = ref.watch(authStateControllerProvider);

    final username = ref.watch(
      textEditingControllerProvider(label: lang?.username ?? ''),
    );
    final password = ref.watch(
      textEditingControllerProvider(label: lang?.password ?? ''),
    );

    ref.listen(authStateControllerProvider, (previous, value) {
      // After a code was asked for, the verification screen takes over.
      if (value.user != null && previous?.verification == null) {
        context.showSnackBar(
          l10n?.registersuccessful ?? lang?.registersuccessful ?? '',
        );
        username.clear();
        password.clear();
        context.pop();
      }
    });

    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: context.pop)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HeadlineRegister(),
                    const SizedBox(height: 32),
                    if (authState.error != null) ...[
                      CottonInlineAlert(
                        type: CottonInlineAlertType.error,
                        title:
                            l10n?.registerErrorGeneric ??
                            "Couldn't create account. Try again.",
                        message: registrationErrorText(
                          authState.error!,
                          l10n,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const FormRegister(),
                    const SizedBox(height: 20),
                    const RegisterButton(),
                    const SizedBox(height: 16),
                    Center(
                      child: Text(
                        l10n?.trustLocalEncrypted ??
                            'Encrypted and stored on this device.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: CottonPalette.of(context).textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
