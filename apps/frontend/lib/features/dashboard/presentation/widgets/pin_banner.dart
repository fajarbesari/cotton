import 'dart:async';

import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class PinMaterialBanner extends ConsumerWidget {
  const PinMaterialBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    void onCreatePin() => unawaited(context.push('/createPin'));

    return CottonInlineAlert(
      type: CottonInlineAlertType.warning,
      title: l10n.protectVaultTitle,
      message: l10n.protectVaultMessage,
      action: CottonButton(
        label: l10n.createpinbutton,
        variant: CottonButtonVariant.secondary,
        height: 40,
        onPressed: onCreatePin,
      ),
    );
  }
}
