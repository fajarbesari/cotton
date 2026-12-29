import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class AboutAndLisenceDialog extends ConsumerWidget {
  const AboutAndLisenceDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final p = CottonPalette.of(context);

    final name = lang?.applicationName ?? 'Cotton';
    final version = lang?.applicationVersion ?? '1.0.0';
    final legalese = l10n?.trustLocalEncrypted ??
        (lang?.applicationLegalese ??
            '© 2026 Cotton. Encrypted notes are stored locally on your device.');

    return AlertDialog(
      backgroundColor: theme.dialogTheme.backgroundColor ?? p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.borderSubtle),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/logo.png', width: 72, height: 72),
            const SizedBox(height: 16),
            Text(
              name,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              version,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: p.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              legalese,
              style: theme.textTheme.bodySmall?.copyWith(
                color: p.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () {
            showLicensePage(
              context: context,
              useRootNavigator: false,
              applicationName: name,
              applicationVersion: version,
              applicationIcon:
                  Image.asset('assets/images/logo.png', width: 56, height: 56),
              applicationLegalese: legalese,
            );
          },
          child: Text(MaterialLocalizations.of(context).viewLicensesButtonLabel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.close ?? 'Close'),
        ),
      ],
    );
  }
}
