import 'dart:async';

import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import '../../../providers/decryption_controller.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class PinDialogDecryption extends HookConsumerWidget {
  const PinDialogDecryption({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.watch(decryptionControllerProvider.notifier);
    final state = ref.watch(decryptionControllerProvider);
    final pin = state.pin;
    final l10n = AppLocalizations.of(context);
    final digits = useTextEditingController();
    final wrongPin = state.isPinValid == false && (state.error == null);

    ref.listen(decryptionControllerProvider, (_, value) {
      if (value.isPinValid == true) {
        final isDialog = ModalRoute.of(context) is PopupRoute;
        if (isDialog) {
          Navigator.of(context).pop(true);
        } else if (context.canPop()) {
          context.pop();
        } else {
          context.go('/cotton');
        }
      }
    });

    return CottonDialog(
      icon: Icons.lock_outline_rounded,
      title: l10n?.enterPinTitle ?? 'Enter PIN',
      message: l10n?.enterPinBody ?? 'Enter your 7-digit PIN to unlock this encrypted note.',
      primaryLabel: l10n?.close ?? 'Close',
      primaryVariant: CottonButtonVariant.secondary,
      onPrimary: () {
        ref.invalidate(decryptionControllerProvider);
        final isDialog = ModalRoute.of(context) is PopupRoute;
        if (isDialog) {
          Navigator.of(context).pop(false);
        } else if (context.canPop()) {
          context.pop();
        } else {
          context.go('/cotton');
        }
      },
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pin == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CottonInlineAlert(
                type: CottonInlineAlertType.warning,
                title: l10n?.noPinTitle ?? 'No PIN yet',
                message: l10n?.noPinBody ?? 'Create a PIN first to protect and unlock your notes.',
                action: CottonButton(
                  label: l10n?.createpinbutton ?? 'Create PIN',
                  variant: CottonButtonVariant.secondary,
                  height: 40,
                  onPressed: () {
                    final router = GoRouter.of(context);
                    final isDialog = ModalRoute.of(context) is PopupRoute;
                    if (isDialog) {
                      Navigator.of(context).pop(false);
                      unawaited(router.push('/createPin'));
                    } else {
                      unawaited(router.pushReplacement('/createPin'));
                    }
                  },
                ),
              ),
            ),
          CottonPinInput(
            length: 7,
            controller: digits,
            // Without a PIN there is nothing to enter yet.
            enabled: pin != null,
            autofocus: pin != null,
            semanticLabel: l10n?.enterPinTitle ?? 'Enter PIN',
            onCompleted: (value) async {
              await notifier.pinValidation(value);
              if (!context.mounted) return;
              // Start over instead of deleting seven digits by hand.
              if (ref.read(decryptionControllerProvider).isPinValid == false) {
                digits.clear();
              }
            },
          ),
          if (wrongPin) ...[
            const SizedBox(height: 12),
            CottonInlineAlert(
              type: CottonInlineAlertType.error,
              message: l10n?.wrongPin ?? 'Incorrect PIN. Try again.',
            ),
          ],
        ],
      ),
    );
  }
}


