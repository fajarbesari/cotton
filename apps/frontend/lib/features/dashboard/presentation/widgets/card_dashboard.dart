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
        // Half a phone's width is too narrow for labels in very large text.
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
        final columns = wide ? 4 : (largeText ? 1 : 2);

        // Rows as tall as their content, so large text sizes never overflow.
        return Column(
          children: [
            for (var i = 0; i < items.length; i += columns) ...[
              if (i > 0) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i) const SizedBox(width: 12),
                      Expanded(
                        child: CardDashboard(
                          dashboard: items[j].$1,
                          icon: items[j].$2,
                          label: items[j].$3,
                          description: items[j].$4,
                          isLoading: loading,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
