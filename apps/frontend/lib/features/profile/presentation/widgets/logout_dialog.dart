import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LogoutDialog extends ConsumerWidget {
  const LogoutDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return CottonDialog(
      icon: Icons.logout_rounded,
      title: l10n?.logoutTitle ?? 'Sign out of Cotton?',
      message: l10n?.logoutBody ?? 'You can sign back in anytime. Your encrypted notes stay on this device.',
      secondaryLabel: l10n?.cancel ?? 'Cancel',
      primaryLabel: l10n?.signOut ?? 'Sign out',
      primaryVariant: CottonButtonVariant.secondary,
      onSecondary: () => Navigator.pop(context, false),
      onPrimary: () => ref.read(authStateControllerProvider.notifier).logout(),
    );
  }
}
