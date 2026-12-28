import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class UserProfile extends HookConsumerWidget {
  const UserProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentUserControllerProvider);
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final name = [state.value?.firstname, state.value?.lastname].whereType<String>().where((e) => e.trim().isNotEmpty).join(' ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonSectionHeader(title: l10n?.accountSection ?? 'Account'),
        const SizedBox(height: 12),
        CottonCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _row(context, l10n?.username ?? 'Username', state.value?.login.username ?? '-'),
              const SizedBox(height: 12),
              Divider(color: p.borderSubtle, height: 1),
              const SizedBox(height: 12),
              _row(context, l10n?.nameLabel ?? 'Name', name.isEmpty ? (l10n?.notSet ?? 'Not set') : name),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final p = CottonPalette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium;
    // In very large text the two would break mid-word side by side.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
      return SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: style?.copyWith(color: p.textSecondary)),
            Text(value, style: style?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }
    return Row(
      children: [
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textSecondary))),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: Text(value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
