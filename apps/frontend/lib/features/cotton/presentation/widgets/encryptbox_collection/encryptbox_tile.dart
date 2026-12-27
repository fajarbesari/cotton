import 'dart:async';
import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class EncryptBoxTile extends ConsumerWidget {
  const EncryptBoxTile({super.key, required this.encryptBox, this.onTap});

  final EncryptBox encryptBox;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    Future<bool?> confirmDelete() {
      return showCottonDialog<bool>(
        context: context,
        builder: (context) => CottonDialog(
          icon: Icons.delete_outline_rounded,
          isDanger: true,
          title: l10n?.moveToRecycleTitle ?? 'Move to recycle bin?',
          message: l10n?.moveToRecycleBody ??
              'This note will be moved to the recycle bin. You can restore it later.',
          secondaryLabel: l10n?.cancel ?? 'Cancel',
          primaryLabel: l10n?.move ?? 'Move',
          primaryVariant: CottonButtonVariant.primary,
          onSecondary: () => Navigator.pop(context, false),
          onPrimary: () => Navigator.pop(context, true),
        ),
      );
    }

    Future<void> deleteNote() async {
      final confirmed = await confirmDelete();
      if (confirmed == true) {
        await ref
            .read(encryptBoxCollectionControllerProvider.notifier)
            .deleteById(encryptBox.id!);
      }
    }

    final status = _status(encryptBox);
    final (statusLabel, statusType, statusIcon) = switch (status) {
      _NoteStatus.ready => (
          l10n?.readyNowBadge ?? 'Ready to unlock',
          CottonBadgeStatus.warning,
          Icons.lock_open_rounded
        ),
      _NoteStatus.scheduled => (
          l10n?.scheduledBadge ?? 'Scheduled',
          CottonBadgeStatus.pending,
          Icons.schedule_rounded
        ),
      _NoteStatus.locked => (
          l10n?.lockedBadge ?? 'Locked',
          CottonBadgeStatus.neutral,
          Icons.lock_outline_rounded
        ),
    };

    final shortId = encryptBox.codecrypt.toString();
    final hasOpened = encryptBox.latestDecryptionAt != null;

    return Dismissible(
      key: ValueKey('encryptbox-${encryptBox.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
      ),
      confirmDismiss: (_) => confirmDelete(),
      onDismissed: (_) async {
        await ref
            .read(encryptBoxCollectionControllerProvider.notifier)
            .deleteById(encryptBox.id!);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: CottonCard(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.shield_outlined,
                        color: p.primaryOnSurface, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n?.noteEncrypted ?? 'Encrypted note',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${l10n?.noteIdShort ?? 'Note ID'} $shortId',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    fit: FlexFit.loose,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: CottonBadge(
                          label: statusLabel,
                          status: statusType,
                          icon: statusIcon),
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: 'Actions',
                    icon: Icon(Icons.more_vert_rounded,
                        color: p.textSecondary, size: 20),
                    onSelected: (value) {
                      if (value == 'delete') {
                        unawaited(deleteNote());
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Row(
                          children: [
                            const Icon(Icons.delete_outline_rounded,
                                size: 18, color: AppColors.error),
                            const SizedBox(width: 8),
                            Text(l10n?.move ?? 'Move'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetaChip(icon: Icons.lock_outline_rounded, label: encryptBox.algorithm),
                  if (encryptBox.scheduleAt != null)
                    _MetaChip(
                        icon: Icons.schedule_rounded,
                        label: encryptBox.scheduleAt!.formattedDateMonth),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                hasOpened
                    ? '${l10n?.lastUnlockedLabel ?? 'Last unlocked'}: ${encryptBox.latestDecryptionAt!.formattedDateMonth}'
                    : (l10n?.neverUnlocked ?? 'Never unlocked'),
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _NoteStatus _status(EncryptBox box) {
    final s = box.scheduleAt;
    if (s == null) return _NoteStatus.locked;
    final now = DateTime.now();
    if (now.isAfter(s.subtract(const Duration(minutes: 5))) && now.isBefore(s)) {
      return _NoteStatus.ready;
    }
    if (now.isBefore(s)) return _NoteStatus.scheduled;
    return _NoteStatus.locked;
  }
}

enum _NoteStatus { locked, scheduled, ready }

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: p.textSecondary),
          const SizedBox(width: 6),
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: p.textSecondary, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}



