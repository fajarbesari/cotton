import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RegisterNavigatorButton extends ConsumerWidget {
  const RegisterNavigatorButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void navigateRegister() => context.push('/register');

    return TextButton(
      onPressed: navigateRegister,
      child: Text(
        l10n?.registerNow ?? "Don't have an account? Sign up",
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: CottonPalette.of(context).primaryOnSurface,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
