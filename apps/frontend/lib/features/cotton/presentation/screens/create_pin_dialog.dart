import 'dart:async';

import 'package:cotton/core/utils/extensions_build_context.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../authentication/providers/current_user_controller.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CreatePinScreen extends HookConsumerWidget {
  const CreatePinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(currentUserControllerProvider.notifier);
    final pin = useState('');
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    final isValid = notifier.pinValidator(pin.value) == null;

    Future<void> onSubmitPin() async {
      if (!isValid) return;
      await notifier.createPin(pin.value);
      if (!context.mounted) return;
      final created =
          ref.read(currentUserControllerProvider).value?.pin != null;
      if (created) {
        context.showSnackBar(l10n?.pinSaved ?? 'PIN saved.');
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/cotton');
        }
      } else {
        context.showSnackBar(
          l10n?.pinSaveError ?? "Couldn't save PIN. Try again.",
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.createPinTitle ?? 'Create PIN')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              // The button stays above the keyboard; the rest scrolls.
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Icon(
                                Icons.lock_outline_rounded,
                                color: p.primaryOnSurface,
                                size: 34,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            l10n?.createPinHeadline ?? 'Protect your vault',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n?.createPinBody ??
                                'Create a 7-digit PIN to unlock your encrypted notes.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: p.textSecondary),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            l10n?.createPinLabel ?? '7-digit PIN',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 12),
                          CottonPinInput(
                            length: 7,
                            autofocus: true,
                            semanticLabel:
                                l10n?.createPinLabel ?? '7-digit PIN',
                            onChanged: (value) => pin.value = value,
                            onSubmitted: (_) => unawaited(onSubmitPin()),
                          ),
                          const SizedBox(height: 16),
                          CottonInlineAlert(
                            type: CottonInlineAlertType.info,
                            message:
                                l10n?.createPinWarning ??
                                "This PIN also works on your other devices. It is encrypted before it syncs. Keep it safe.",
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  CottonButton(
                    label: l10n?.savePin ?? 'Save PIN',
                    icon: Icons.lock_outline_rounded,
                    expand: true,
                    onPressed: isValid
                        ? () {
                            unawaited(onSubmitPin());
                          }
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
