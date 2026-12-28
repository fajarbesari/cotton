import 'dart:async';
import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/pin_dialog.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/decryption_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/countdown.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class NearestElapsedCard extends HookConsumerWidget {
  const NearestElapsedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentNearestEncryptBoxControllerProvider);
    // Keeps the provider alive from the dialog to the unlocked note.
    ref.watch(decryptionControllerProvider.notifier);
    final validated = useState<bool?>(null);
    final p = CottonPalette.of(context);
    final l10n = AppLocalizations.of(context)!;

    Future<void> onDecryption() async {
      final box = state.encryptBox;
      if (box == null) return;
      validated.value = await showDialog<bool>(
        context: context,
        builder: (context) => const PinDialogDecryption(),
      );

      if (!context.mounted) return;
      if (validated.value != true) {
        // However the dialog was closed, the next one starts without the
        // error of this one.
        ref.invalidate(decryptionControllerProvider);
        return;
      }
      unawaited(ref.read(decryptionControllerProvider.notifier).decryption(box));
      unawaited(context.push('/decryption'));
    }

    final schedule = state.encryptBox?.scheduleAt;
    if (schedule == null) return const SizedBox.shrink();

    // The window opens before the expiry time that the note is scheduled for.
    final opensAt = schedule.subtract(NearestEncryptBoxModel.readyWindow);

    return CottonCard(
      padding: const EdgeInsets.all(16),
      showBorder: true,
      borderColor: AppColors.error.withValues(alpha: 0.45),
      backgroundColor: AppColors.error.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CottonBadge(
                label: l10n.readyNowBadge,
                status: CottonBadgeStatus.error,
                icon: Icons.lock_open_rounded,
              ),
              const Spacer(),
              Text(
                l10n.noteIdLabel('${state.encryptBox?.codecrypt ?? ''}'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: p.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.decryptBeforeErased,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.autoErasesIn,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 6),
          Countdown(
            dateTime: schedule,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.readyNowBody,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.calendar_today_rounded, size: 16, color: p.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.unlockWindowOpened(opensAt.formattedDateMonth, opensAt.formattedTime),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CottonButton(
            label: l10n.decryptNow,
            icon: Icons.lock_open_rounded,
            expand: true,
            onPressed: onDecryption,
          ),
        ],
      ),
    );
  }
}
