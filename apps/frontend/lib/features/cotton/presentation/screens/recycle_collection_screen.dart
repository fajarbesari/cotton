import 'dart:async';
import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/recycle_encryptbox_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton/widgets/pull_to_sync.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class RecycleCollectionScreen extends ConsumerWidget {
  const RecycleCollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.recycleBinTitle ?? 'Recycle bin')),
      body: const SafeArea(child: RecycleCollectionView()),
    );
  }
}

class RecycleCollectionView extends ConsumerWidget {
  const RecycleCollectionView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(recycleEncryptBoxControllerProvider);
    final l10n = AppLocalizations.of(context);

    if (state.isEmpty) {
      return PullToSync.fill(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: CottonLayout.maxPageWidth),
              child: CottonEmptyState(
                icon: Icons.delete_outline_rounded,
                title: l10n?.recycleEmptyTitle ?? 'Recycle bin is empty',
                message: l10n?.recycleEmptyBody ??
                    'Notes moved here can be restored or permanently deleted.',
              ),
            ),
          ),
        ),
      );
    }

    final list = LayoutBuilder(
      builder: (context, constraints) {
        final windowWidth = MediaQuery.sizeOf(context).width;
        final useGrid = windowWidth >= CottonBreakpoints.medium;

        if (useGrid) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: PageBodyContainer(
              maxWidth: CottonLayout.maxPageWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CottonInlineAlert(
                    type: CottonInlineAlertType.info,
                    message: l10n?.recycleInfo ??
                        'Notes here can be restored until you delete them permanently.',
                  ),
                  const SizedBox(height: 12),
                  // Rows rather than a grid: a fixed tile height would cut
                  // off stacked buttons and large text.
                  for (var i = 0; i < state.length; i += 2) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _RecycleTile(encryptBox: state[i])),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < state.length
                              ? _RecycleTile(encryptBox: state[i + 1])
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          );
        }

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            PageBodyContainer(
              maxWidth: CottonLayout.maxPageWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CottonInlineAlert(
                    type: CottonInlineAlertType.info,
                    message: l10n?.recycleInfo ??
                        'Notes here can be restored until you delete them permanently.',
                  ),
                  const SizedBox(height: 12),
                  for (final box in state) ...[
                    _RecycleTile(encryptBox: box),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
    return PullToSync(child: list);
  }
}

class _RecycleTile extends ConsumerWidget {
  const _RecycleTile({required this.encryptBox});
  final EncryptBox encryptBox;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.watch(recycleEncryptBoxControllerProvider.notifier);
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    Future<void> destroy() async {
      if (encryptBox.id == null) return;
      final confirm = await showCottonDialog<bool>(
        context: context,
        builder: (ctx) => CottonDialog(
          icon: Icons.delete_forever_rounded,
          isDanger: true,
          title: l10n?.deleteForeverTitle ?? 'Delete this note permanently?',
          message: l10n?.deleteForeverBody ??
              "This can't be undone. The note will be removed from all your devices.",
          secondaryLabel: l10n?.cancel ?? 'Cancel',
          primaryLabel: l10n?.deleteForever ?? 'Delete permanently',
          onSecondary: () => Navigator.pop(ctx, false),
          onPrimary: () => Navigator.pop(ctx, true),
        ),
      );
      if (confirm == true) {
        await notifier.destroyById(encryptBox.id!);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  l10n?.deletedForeverSuccess ?? 'Note permanently deleted.')));
        }
      }
    }

    Future<void> restore() async {
      if (encryptBox.id == null) return;
      await notifier.restoreById(encryptBox.id!);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(l10n?.restoreSuccess ?? 'Note restored.')));
      }
    }

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, color: p.primaryOnSurface, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(l10n?.noteEncrypted ?? 'Encrypted note',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: p.textPrimary, fontWeight: FontWeight.w700)),
              ),
              Text('${l10n?.noteIdShort ?? 'Note ID'} ${encryptBox.codecrypt}',
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: p.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
              '${l10n?.deletedOn ?? 'Deleted on'}: ${encryptBox.deletedAt?.formattedDateMonth ?? '-'}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: p.textSecondary)),
          const SizedBox(height: 12),
          CottonButtonPair(
            gap: 10,
            secondary: CottonButton(
              label: l10n?.restore ?? 'Restore',
              variant: CottonButtonVariant.secondary,
              height: 40,
              icon: Icons.restore_rounded,
              onPressed: () {
                unawaited(restore());
              },
            ),
            primary: CottonButton(
              label: l10n?.deleteForever ?? 'Delete permanently',
              variant: CottonButtonVariant.primary,
              height: 40,
              icon: Icons.delete_forever_rounded,
              onPressed: () {
                unawaited(destroy());
              },
            ),
          ),
        ],
      ),
    );
  }
}

