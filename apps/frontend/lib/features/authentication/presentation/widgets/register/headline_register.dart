import 'package:cotton/features/authentication/presentation/widgets/auth_headline.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';

class HeadlineRegister extends StatelessWidget {
  const HeadlineRegister({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AuthHeadline(
      icon: Icons.person_add_alt_1_rounded,
      title: l10n?.registerLocalTitle ?? 'Create your account',
      subtitle:
          l10n?.registerLocalSubtitle ??
          "We'll email you a 6-digit code to confirm your address.",
    );
  }
}
