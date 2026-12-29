import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/clock.dart';
import '../../../authentication/domain/entities/user.dart';
import '../../../authentication/providers/current_user_controller.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class GreetingProfile extends ConsumerWidget {
  const GreetingProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserControllerProvider);
    final hasPin = user.value?.pin != null;
    final username = user.value?.displayName;
    final p = CottonPalette.of(context);
    final l10n = AppLocalizations.of(context)!;

    final greeting = _greeting(l10n, username);
    final subtitle = hasPin ? l10n.vaultReadySubtitle : l10n.vaultSetupSubtitle;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: p.textSecondary,
                      ),
                ),
                const SizedBox(height: 8),
                // The clock moves to its own line when the two do not fit.
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasPin ? Icons.verified_user_outlined : Icons.shield_outlined,
                          size: 14,
                          color: hasPin ? AppColors.success : p.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            hasPin ? l10n.vaultProtectedTitle : l10n.protectVaultTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: hasPin ? AppColors.success : p.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    Clock(
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: p.textSecondary,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const CircleAvatarProfile(),
        ],
      ),
    );
  }

  String _greeting(AppLocalizations l10n, String? username) {
    final hour = DateTime.now().hour;
    final hasName = username != null && username.isNotEmpty;
    if (hour >= 5 && hour < 12) {
      return hasName ? l10n.greetingMorningName(username) : l10n.greetingMorning;
    } else if (hour >= 12 && hour < 17) {
      return hasName ? l10n.greetingAfternoonName(username) : l10n.greetingAfternoon;
    } else if (hour >= 17 && hour < 21) {
      return hasName ? l10n.greetingEveningName(username) : l10n.greetingEvening;
    }
    return hasName ? l10n.greetingNightName(username) : l10n.greetingNight;
  }
}

class CircleAvatarProfile extends ConsumerWidget {
  const CircleAvatarProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentProfileImageProvider);
    final user = ref.watch(currentUserControllerProvider).value;
    final username = user?.displayName ?? '';
    final l10n = AppLocalizations.of(context);
    final initials = username.isNotEmpty ? username.characters.first.toUpperCase() : null;
    return Semantics(
      label: username.isNotEmpty ? (l10n?.profileSemantics(username) ?? 'Profile: $username') : (l10n?.navProfile ?? 'Profile'),
      child: CottonAvatar(
        image: state,
        initials: initials,
        size: 44,
        icon: Icons.person_rounded,
      ),
    );
  }
}

