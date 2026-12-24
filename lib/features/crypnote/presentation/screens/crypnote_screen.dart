import 'dart:async';
import 'package:crypnote/features/crypnote/providers/current_localization_controller.dart';
import 'package:crypnote/features/crypnote/providers/current_nearest_encryptbox_controller.dart';
import 'package:crypnote/features/crypnote/providers/nearest_encryptbox_notifier.dart';
import 'package:crypnote/features/crypnote/providers/schedule_reminder_service_provider.dart';
import 'package:crypnote/features/crypnote/providers/os_notification_service_provider.dart';
import 'package:crypnote/features/dashboard/providers/dashboard_controller.dart';
import 'package:crypnote/features/crypnote/domain/models/nearest_encryptbox_model.dart';
import 'package:crypnote/features/dashboard/presentation/widgets/card_latest.dart';
import 'package:crypnote/features/dashboard/presentation/widgets/near_on_elapsed_card.dart';
import 'package:crypnote/features/dashboard/presentation/widgets/near_waiting_card.dart';
import 'package:crypnote/features/dashboard/presentation/widgets/greeting_profile.dart';
import '../../../authentication/providers/current_user_controller.dart';
import '../../../../core/static/spacing.dart';
import '../../../dashboard/presentation/widgets/card_dashboard.dart';
import '../../../dashboard/presentation/widgets/pin_banner.dart';

import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CrypnoteScreen extends HookConsumerWidget {
  const CrypnoteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pin = ref.watch(currentUserControllerProvider).value?.pin;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: LayoutSpacing.marginVertical,
            children: [
              SizedBox(height: LayoutSpacing.spacer),
              if (pin == null) ...[PinMaterialBanner()],
              CrypnoteContent(),
            ],
          ),
        ),
      ),
    );
  }
}

class CrypnoteContent extends HookConsumerWidget {
  const CrypnoteContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardControllerProvider);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ElementSpacing.horizontal,
        vertical: ElementSpacing.vertical,
      ),
      child: Column(
        spacing: ElementSpacing.vertical,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GreetingProfile(),
          NearestContainer(),
          state.last != null ? LatestCard() : SizedBox.shrink(),
          DashboardGrid(),
        ],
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
    final osNotificationService = ref.watch(osNotificationServiceProvider);

    // In-app reminder fallback while app is open.
    reminderService.scheduleFor(
      near.encryptBox,
      context,
      onDue: () {
        ref.read(currentNearestEncryptBoxControllerProvider.notifier).refresh();
      },
    );

    // Best-effort OS notification (re)schedule when nearest note is visible.
    final nearestBox = near.encryptBox;
    if (nearestBox != null && nearestBox.reminderEnabled && nearestBox.scheduleAt != null) {
      unawaited(osNotificationService.scheduleForEncryptBox(nearestBox));
    }

    ref.listen(nearestEncryptBoxProvider, (prev, value) {
      value.maybeWhen(
        data: (data) {
          if (data == NearestFlow.nothing) {
            unawaited(
              ref
                  .read(currentNearestEncryptBoxControllerProvider.notifier)
                  .refresh(),
            );
          }

          if (data == NearestFlow.ready && prev?.value != NearestFlow.ready) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(content: Text('A scheduled note is ready to decrypt (5 minutes left).')),
            );
          }

          if (data == NearestFlow.expired) {
            final encryptBox = near.encryptBox;
            if (encryptBox != null) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('A scheduled note expired and was permanently erased.')),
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
      data: (data) => switch (data) {
        NearestFlow.nothing => const SizedBox.shrink(),
        NearestFlow.waiting => const NearestWaitingCard(),
        NearestFlow.ready => const NearestElapsedCard(),
        NearestFlow.expired => const SizedBox.shrink(),
      },
      error: (e, s) => Center(child: Text(e.toString())),
      loading: () => const SizedBox.shrink(),
    );
  }
}

class LocalizationView extends ConsumerWidget {
  const LocalizationView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(
      currentLocalizationControllerProvider.notifier,
    );
    return DropdownButton<Locale>(
      items: controller.supportedLocale
          .map((e) => DropdownMenuItem(value: e, child: Text(e.languageCode)))
          .toList(),
      onChanged: (value) =>
          value != null ? controller.changeLocale(value) : null,
    );
  }
}
