import 'package:cotton/features/authentication/presentation/widgets/auth_headline.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';

class HeadlineLogin extends StatelessWidget {
  const HeadlineLogin({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AuthHeadline(
      icon: Icons.shield_outlined,
      title: l10n?.loginWelcomeBack ?? 'Welcome back',
      subtitle:
          l10n?.loginSubtitle ??
          'Sign in with your email to open your encrypted notes.',
    );
  }
}
