import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class AboutAndLisenceDialog extends ConsumerWidget {
  const AboutAndLisenceDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    return AboutDialog(
      applicationName: lang?.applicationName ?? 'Cotton',
      applicationVersion: lang?.applicationVersion ?? '1.0.0',
      applicationLegalese: l10n?.trustLocalEncrypted ?? (lang?.applicationLegalese ?? '? 2026 Cotton. Encrypted notes are stored locally on your device.'),
      applicationIcon: Image.asset('assets/images/logo.png', width: 72, height: 72),
    );
  }
}
