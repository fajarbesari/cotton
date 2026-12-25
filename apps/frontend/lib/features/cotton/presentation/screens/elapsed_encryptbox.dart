import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/elapsed_vault_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/countdown.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ElapsedcottonScreen extends ConsumerWidget {
  const ElapsedcottonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(elapsedVaultControllerProvider);
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    Widget cardFor(item) {
      final schedule = item.scheduleAt;
      if (schedule == null) return const SizedBox.shrink();
      final ready =
          DateTime.now().isAfter(schedule.subtract(const Duration(minutes: 5)));
      return CottonCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CottonBadge(
              label: ready
                  ? (l10n?.readyNowBadge ?? 'Ready to unlock')
                  : (l10n?.scheduledBadge ?? 'Scheduled'),
              status:
                  ready ? CottonBadgeStatus.warning : CottonBadgeStatus.pending,
              icon: ready ? Icons.lock_open_rounded : Icons.schedule_rounded,
            ),
            const SizedBox(height: 10),
            Text(
                ready
                    ? (l10n?.autoErasesIn ?? 'Expires in')
                    : (l10n?.unlocksIn ?? 'Unlocks in'),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: p.textSecondary)),
            const SizedBox(height: 4),
            Countdown(
              dateTime: schedule,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: ready ? AppColors.error : p.primaryOnSurface,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar:
          AppBar(title: Text(l10n?.scheduledNotesTitle ?? 'Scheduled notes')),
      body: SafeArea(
        child: state.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: CottonLayout.maxPageWidth),
                    child: CottonEmptyState(
                      icon: Icons.schedule_rounded,
                      title: l10n?.noScheduledNotes ?? 'No scheduled notes',
                      message: l10n?.noScheduledNotesBody ??
                          'Notes with an unlock schedule will appear here.',
                    ),
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final windowWidth = MediaQuery.sizeOf(context).width;
                  final useGrid =
                      windowWidth >= CottonBreakpoints.medium;
                  if (useGrid) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: PageBodyContainer(
                        maxWidth: CottonLayout.maxPageWidth,
                        child: GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 480,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            mainAxisExtent: 140,
                          ),
                          itemCount: state.length,
                          itemBuilder: (context, index) =>
                              cardFor(state[index]),
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    itemCount: state.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      return PageBodyContainer(
                        maxWidth: CottonLayout.maxPageWidth,
                        child: cardFor(state[index]),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

