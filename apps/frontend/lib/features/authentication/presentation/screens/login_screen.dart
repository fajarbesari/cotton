import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/features/authentication/presentation/widgets/login/login_button.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';

import '../../providers/auth_controller.dart';
import '../../providers/current_auth_notifier.dart';
import '../../../../core/utils/extensions_build_context.dart';
import '../widgets/login/form_login.dart';
import '../widgets/login/headline_login.dart';
import '../widgets/login/register_navigator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LoginScreen extends HookConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    useEffect(() {
      unawaited(Future.microtask(() => ref.read(authStateControllerProvider.notifier).clearError()));
      return null;
    }, const []);
    final authState = ref.watch(authStateControllerProvider);

    ref.listen(currentAuthProvider, (_, value) {
      if (value == AuthGuard.authenticated) {
        context.showSnackBar(l10n?.authenticationsuccessful ?? lang?.authenticationsuccessful ?? '');
      }
    });

    ref.listen(authStateControllerProvider, (_, value) {
      if (value.error != null) {
        // keep inline alert via state; also clear controller error after showing? keep state for inline.
      }
    });

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const HeadlineLogin(),
                  const SizedBox(height: 32),
                  if (authState.error != null) ...[
                    CottonInlineAlert(
                      type: CottonInlineAlertType.error,
                      title: l10n?.loginErrorGeneric ?? 'Sign in failed',
                      message: _friendlyAuthError(authState.error!, l10n),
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
                      l10n?.trustLocalEncrypted ?? 'Encrypted and stored on this device.',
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
    );
  }

  String _friendlyAuthError(String error, AppLocalizations? l10n) {
    final lower = error.toLowerCase();
    if (lower.contains('invalid') || lower.contains('credential') || lower.contains('password') || lower.contains('not found')) {
      return l10n?.loginErrorInvalid ?? "Username or password doesn't match.";
    }
    return l10n?.loginErrorGeneric ?? "Couldn't sign in right now. Try again.";
  }
}
