import 'dart:async';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/features/authentication/presentation/widgets/auth_text_link.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/headline_register.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/register_button.dart';
import 'package:cotton_ui/cotton_ui.dart';

import '../../providers/auth_controller.dart';
import '../utils/auth_error_text.dart';
import '../widgets/register/form_register.dart';
import 'login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RegisterScreen extends HookConsumerWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.watch(authStateControllerProvider.notifier);
    useEffect(() {
      unawaited(Future.microtask(controller.clearError));
      return null;
    }, const []);
    final authState = ref.watch(authStateControllerProvider);

    ref.listen(authStateControllerProvider, (previous, value) {
      // After a code was asked for, the verification screen takes over.
      if (value.user != null &&
          value.user != previous?.user &&
          previous?.verification == null) {
        context.go('/login', extra: LoginScreen.accountReady);
      }
    });

    // Nothing to go back to when the page was opened by its address.
    void backToLogin() =>
        context.canPop() ? context.pop() : context.go('/login');

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // After the frame: providers must not change while a route is closing.
        // The sign-in screen would show this screen's error as its own.
        if (didPop) unawaited(Future.microtask(controller.clearError));
      },
      child: Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: backToLogin)),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HeadlineRegister(),
                        const SizedBox(height: 32),
                        if (authState.error case final error?) ...[
                          CottonInlineAlert(
                            type: CottonInlineAlertType.error,
                            title:
                                l10n?.registerErrorGeneric ??
                                'Account not created',
                            message: registrationErrorText(error, l10n),
                          ),
                          const SizedBox(height: 16),
                        ],
                        const FormRegister(),
                        const SizedBox(height: 20),
                        const RegisterButton(),
                        const SizedBox(height: 12),
                        Center(
                          child: AuthTextLink(
                            label:
                                l10n?.registerHaveAccount ??
                                'Already have an account? Sign in',
                            onPressed: backToLogin,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: Text(
                            l10n?.trustEncryptedSync ??
                                'Notes are encrypted before they sync.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: CottonPalette.of(
                                    context,
                                  ).textSecondary,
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
        ),
      ),
    );
  }
}
