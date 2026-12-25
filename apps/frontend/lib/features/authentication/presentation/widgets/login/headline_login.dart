import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class HeadlineLogin extends ConsumerWidget {
  const HeadlineLogin({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.shield_outlined, color: p.primaryOnSurface, size: 28),
        ),
        const SizedBox(height: 20),
        Text(
          l10n?.loginWelcomeBack ?? 'Welcome back',
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n?.loginSubtitle ?? 'Unlock your encrypted vault on this device.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.textSecondary),
        ),
      ],
    );
  }
}
