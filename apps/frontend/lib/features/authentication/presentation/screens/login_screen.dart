import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/presentation/widgets/login/login_button.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';

import '../../providers/auth_controller.dart';
import '../../../../core/utils/extensions_build_context.dart';
import '../utils/auth_error_text.dart';
import '../widgets/login/form_login.dart';
import '../widgets/login/headline_login.dart';
import '../widgets/login/register_navigator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LoginScreen extends HookConsumerWidget {
  const LoginScreen({super.key});

  /// Passed as the route's `extra` after registering, so the screen says that
  /// the account is ready and the user only has to sign in.
  static const accountReady = 'accountReady';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    useEffect(() {
      unawaited(Future.microtask(() => ref.read(authStateControllerProvider.notifier).clearError()));
      return null;
    }, const []);
    final authState = ref.watch(authStateControllerProvider);
    final isAccountReady = GoRouterState.of(context).extra == accountReady;

    // Only after signing in here: a session that is restored when the app opens
    // also passes this screen.
    ref.listen(authStateControllerProvider, (previous, value) {
      if (previous?.isLoading == true &&
          previous?.isAuthenticated != true &&
          value.isAuthenticated == true) {
        context.showSnackBar(l10n?.authenticationsuccessful ?? lang?.authenticationsuccessful ?? '');
      }
    });

    return Scaffold(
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
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const HeadlineLogin(),
                      const SizedBox(height: 32),
                      if (authState.error case final error?) ...[
                        CottonInlineAlert(
                          type: CottonInlineAlertType.error,
                          title: l10n?.loginErrorTitle ?? "Couldn't sign in",
                          message: loginErrorText(error, l10n),
                        ),
                        const SizedBox(height: 16),
                      ] else if (isAccountReady) ...[
                        CottonInlineAlert(
                          type: CottonInlineAlertType.success,
                          title: l10n?.loginAccountReadyTitle ?? 'Your account is ready',
                          message: l10n?.loginAccountReadyMessage ?? 'Sign in to open your notes.',
                        ),
                        const SizedBox(height: 16),
                      ],
                      const FormLogin(),
                      const SizedBox(height: 20),
                      const LoginButton(),
                      const SizedBox(height: 12),
                      const Center(child: RegisterNavigatorButton()),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          l10n?.trustEncryptedSync ?? 'Notes are encrypted before they sync.',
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
      ),
    );
  }
}
