import 'dart:async';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/nearest_encryptbox_notifier.dart';
import 'package:cotton/features/cotton/providers/schedule_reminder_service_provider.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/dashboard/presentation/widgets/card_latest.dart';
import 'package:cotton/features/dashboard/presentation/widgets/near_on_elapsed_card.dart';
import 'package:cotton/features/dashboard/presentation/widgets/near_waiting_card.dart';
import 'package:cotton/features/dashboard/presentation/widgets/greeting_profile.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton/widgets/pull_to_sync.dart';
import '../../../authentication/providers/current_user_controller.dart';
import '../../../dashboard/presentation/widgets/card_dashboard.dart';
import '../../../dashboard/presentation/widgets/pin_banner.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CottonScreen extends HookConsumerWidget {
  const CottonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserControllerProvider).value;
    final dashboard = ref.watch(dashboardControllerProvider);
    final hasPin = user?.pin != null;
    final l10n = AppLocalizations.of(context)!;
    final width = MediaQuery.sizeOf(context).width;
    final showBottomNav = CottonLayout.showBottomNav(width);

    return Scaffold(
      body: SafeArea(
        child: PullToSync(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: PageBodyContainer(
              maxWidth: CottonLayout.maxPageWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const GreetingProfile(),
                  const SizedBox(height: 16),
                  if (!hasPin) ...[
                    const PinMaterialBanner(),
                    const SizedBox(height: 16),
                  ],
                  const NearestContainer(),
                  if (dashboard.error != null) ...[
                    CottonInlineAlert(
                      type: CottonInlineAlertType.error,
                      title: l10n.dashboardLoadErrorTitle,
                      message: dashboard.error!,
                      action: CottonButton(
                        label: l10n.retry,
                        variant: CottonButtonVariant.secondary,
                        height: 40,
                        onPressed: () => ref
                            .read(dashboardControllerProvider.notifier)
                            .initialize(),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  CottonSectionHeader(title: l10n.vaultOverview),
                  const SizedBox(height: 12),
                  const DashboardGrid(),
                  const SizedBox(height: 24),
                  CottonSectionHeader(title: l10n.recentActivity),
                  const SizedBox(height: 12),
                  const LatestCard(),
                  if (dashboard.hasLoaded && (dashboard.amount ?? 0) == 0) ...[
                    const SizedBox(height: 24),
                    CottonEmptyState(
                      icon: Icons.shield_outlined,
                      title: l10n.vaultEmptyTitle,
                      message: l10n.vaultEmptyMessage,
                    ),
                  ],
                  SizedBox(height: showBottomNav ? 88 : 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NearestContainer extends HookConsumerWidget {
  const NearestContainer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(nearestEncryptBoxProvider);
    final near = ref.watch(currentNearestEncryptBoxControllerProvider);
    final reminderService = ref.watch(scheduleReminderServiceProvider);
    final l10n = AppLocalizations.of(context)!;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      reminderService.scheduleFor(
        near.encryptBox,
        context,
        onDue: () {
          unawaited(ref.read(currentNearestEncryptBoxControllerProvider.notifier).refresh());
        },
      );
    });

    ref.listen(nearestEncryptBoxProvider, (prev, value) {
      value.maybeWhen(
        data: (data) {
          if (data == NearestFlow.nothing && prev?.value != NearestFlow.nothing) {
            unawaited(
              ref
                  .read(currentNearestEncryptBoxControllerProvider.notifier)
                  .refresh(),
            );
          }

          if (data == NearestFlow.ready && prev?.value != NearestFlow.ready) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(content: Text(l10n.scheduledReadySnack)),
            );
          }

          if (data == NearestFlow.expired && prev?.value != NearestFlow.expired) {
            final encryptBox = near.encryptBox;
            if (encryptBox != null) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(l10n.scheduledErasedSnack)),
              );
              unawaited(
                ref
                    .read(currentNearestEncryptBoxControllerProvider.notifier)
                    .destroy(encryptBox),
              );
            } else {
              unawaited(
                ref
                    .read(currentNearestEncryptBoxControllerProvider.notifier)
                    .refresh(),
              );
            }
          }
        },
        orElse: () {},
      );
    });

    return state.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      data: (data) {
        final Widget? card = switch (data) {
          NearestFlow.nothing => null,
          NearestFlow.waiting => const NearestWaitingCard(),
          NearestFlow.ready => const NearestElapsedCard(),
          NearestFlow.expired => null,
        };
        if (card == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CottonSectionHeader(title: l10n.needsAttention),
            const SizedBox(height: 12),
            card,
            const SizedBox(height: 24),
          ],
        );
      },
      error: (e, s) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: CottonInlineAlert(
          type: CottonInlineAlertType.error,
          title: l10n.nearestLoadErrorTitle,
          message: l10n.nearestLoadErrorMessage,
          action: CottonButton(
            label: l10n.retry,
            variant: CottonButtonVariant.secondary,
            height: 40,
            onPressed: () => ref
                .read(currentNearestEncryptBoxControllerProvider.notifier)
                .refresh(),
          ),
        ),
      ),
      loading: () => const SizedBox.shrink(),
    );
  }
}
