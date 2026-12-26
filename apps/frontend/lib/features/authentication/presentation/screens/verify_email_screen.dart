import 'dart:async';

import 'package:cotton/core/utils/extensions_build_context.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/auth_controller.dart';
import '../utils/auth_error_text.dart';

/// Asks for the code emailed to a new account. Opens when
/// [AuthState.verification] is set.
class VerifyEmailScreen extends HookConsumerWidget {
  const VerifyEmailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final palette = CottonPalette.of(context);
    final text = Theme.of(context).textTheme;
    final state = ref.watch(authStateControllerProvider);
    final controller = ref.watch(authStateControllerProvider.notifier);
    final code = useTextEditingController();
    final incomplete = useState(false);

    final verification = state.verification;
    final wait = _useSecondsUntil(verification?.resendAt);

    Future<void> submit() async {
      if (state.isLoading) return;
      incomplete.value = code.text.length != 6;
      if (incomplete.value) return;
      if (!await controller.verifyEmail(code.text) || !context.mounted) return;
      if (ref.read(authStateControllerProvider).isAuthenticated == true) {
        context.pop();
        return;
      }
      context.showSnackBar(
        l10n?.registersuccessful ?? 'Account created successfully.',
      );
      context.go('/login');
    }

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // After the frame: providers must not change while a route is closing.
        if (didPop) unawaited(Future.microtask(controller.leaveVerification));
      },
      child: Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => context.pop())),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n?.verifyEmailTitle ?? 'Check your email',
                      style: text.headlineLarge?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n?.verifyEmailSubtitle(verification?.email ?? '') ??
                          'We sent a 6-digit code to ${verification?.email}.',
                      style: text.bodyLarge?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (state.error case final error?) ...[
                      CottonInlineAlert(
                        type: CottonInlineAlertType.error,
                        title: l10n?.verifyErrorTitle ?? 'Not verified yet',
                        message: registrationErrorText(error, l10n),
                      ),
                      const SizedBox(height: 16),
                    ],
                    CottonTextField(
                      controller: code,
                      label: l10n?.verifyCodeLabel ?? 'Verification code',
                      hintText: '123456',
                      helperText:
                          l10n?.verifyCodeHelper ??
                          "Can't find it? Check your spam folder.",
                      errorText: incomplete.value
                          ? l10n?.verifyCodeIncomplete ??
                                'Enter the 6-digit code.'
                          : null,
                      prefixIcon: Icons.pin_outlined,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofocus: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      onSubmitted: (_) => unawaited(submit()),
                    ),
                    const SizedBox(height: 20),
                    CottonButton(
                      label: l10n?.verifyButton ?? 'Verify email',
                      icon: Icons.verified_outlined,
                      expand: true,
                      isLoading: state.isLoading,
                      onPressed: state.isLoading ? null : () => unawaited(submit()),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: state.isLoading || wait > 0
                            ? null
                            : () {
                                code.clear();
                                unawaited(controller.resendCode());
                              },
                        child: Text(
                          wait > 0
                              ? l10n?.verifyResendIn(wait) ??
                                    'Send a new code in ${wait}s'
                              : l10n?.verifyResend ?? 'Send a new code',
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

  /// Seconds left until [time], counting down.
  int _useSecondsUntil(DateTime? time) {
    int left() => time == null
        ? 0
        : (time.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    final seconds = useState(left());
    useEffect(() {
      seconds.value = left();
      final timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        seconds.value = left();
        if (seconds.value <= 0) timer.cancel();
      });
      return timer.cancel;
    }, [time]);
    return seconds.value;
  }
}
