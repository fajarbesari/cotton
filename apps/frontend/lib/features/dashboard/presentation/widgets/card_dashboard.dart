import 'package:cotton/core/components/card_dashboard.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class DashboardGrid extends HookConsumerWidget {
  const DashboardGrid({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardControllerProvider);
    final l10n = AppLocalizations.of(context)!;
    final loading = state.isLoading && !state.hasLoaded;

    String v(int? n) => (n ?? 0).toString();

    return GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.0,
      children: [
        CardDashboard(
          dashboard: v(state.amount),
          icon: Icons.shield_outlined,
          label: l10n.statTotalNotes,
          description: l10n.statTotalNotesDesc,
          isLoading: loading,
        ),
        CardDashboard(
          dashboard: v(state.waiting),
          icon: Icons.schedule_rounded,
          label: l10n.statScheduled,
          description: l10n.statScheduledDesc,
          isLoading: loading,
        ),
        CardDashboard(
          dashboard: v(state.destroyed),
          icon: Icons.delete_outline_rounded,
          label: l10n.statRecycleBin,
          description: l10n.statRecycleBinDesc,
          isLoading: loading,
        ),
        CardDashboard(
          dashboard: v(state.importance),
          icon: Icons.star_outline_rounded,
          label: l10n.statImportant,
          description: l10n.statImportantDesc,
          isLoading: loading,
        ),
      ],
    );
  }
}
