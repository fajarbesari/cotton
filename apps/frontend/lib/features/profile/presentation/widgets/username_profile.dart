import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/profile/presentation/widgets/profile_row.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class UserProfile extends ConsumerWidget {
  const UserProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserControllerProvider).value;
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('en'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonSectionHeader(title: l10n.accountSection),
        const SizedBox(height: 12),
        ProfileRows(
          children: [
            ProfileRow(
              label: l10n.username,
              value: user?.displayName ?? '-',
              valueFlex: 2,
            ),
            // Accounts from before email sign-in have only a username.
            if (user?.email case final email?)
              ProfileRow(label: l10n.emailLabel, value: email, valueFlex: 2),
          ],
        ),
      ],
    );
  }
}
