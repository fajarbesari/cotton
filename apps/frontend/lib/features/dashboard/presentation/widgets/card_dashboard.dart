import 'package:cotton/core/components/card_dashboard.dart';
import 'package:cotton/core/utils/responsive.dart';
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

    final items = [
      (
        v(state.amount),
        Icons.shield_outlined,
        l10n.statTotalNotes,
        l10n.statTotalNotesDesc,
      ),
      (
        v(state.waiting),
        Icons.schedule_rounded,
        l10n.statScheduled,
        l10n.statScheduledDesc,
      ),
      (
        v(state.destroyed),
        Icons.delete_outline_rounded,
        l10n.statRecycleBin,
        l10n.statRecycleBinDesc,
      ),
      (
        v(state.importance),
        Icons.star_outline_rounded,
        l10n.statImportant,
        l10n.statImportantDesc,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= CottonBreakpoints.medium;
        final crossAxisCount = wide ? 4 : 2;
        final aspect = wide ? 1.25 : 1.0;
        return GridView.count(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: aspect,
          children: [
            for (final item in items)
              CardDashboard(
                dashboard: item.$1,
                icon: item.$2,
                label: item.$3,
                description: item.$4,
                isLoading: loading,
              ),
          ],
        );
      },
    );
  }
}
