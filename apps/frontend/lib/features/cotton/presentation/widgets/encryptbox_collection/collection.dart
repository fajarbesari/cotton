import 'dart:async';

import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/decryption_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/encryptbox_tile.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/pin_dialog.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/pull_to_sync.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CollectionView extends HookConsumerWidget {
  const CollectionView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collection = ref.watch(encryptBoxCollectionControllerProvider);
    // Keeps the provider alive from the dialog to the unlocked note.
    ref.watch(decryptionControllerProvider.notifier);
    final validated = useState<bool?>(null);
    final l10n = AppLocalizations.of(context);

    Future<void> onDecryption(EncryptBox encryptBox) async {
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
      unawaited(ref.read(decryptionControllerProvider.notifier).decryption(encryptBox));
      unawaited(context.push('/decryption'));
    }

    final items = collection.encryptBoxCollection;
    if (items == null) {
      // Not loaded yet, which is not the same as having no notes.
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return PullToSync.fill(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: CottonEmptyState(
              icon: Icons.shield_outlined,
              title: l10n?.emptycollection ?? 'No encrypted notes yet',
              message: l10n?.trustLocalEncrypted ??
                  'Encrypted and stored on this device.',
            ),
          ),
        ),
      );
    }

    final list = LayoutBuilder(
      builder: (context, constraints) {
        final windowWidth = MediaQuery.sizeOf(context).width;
        final showBottomNav = CottonLayout.showBottomNav(windowWidth);
        final useGrid = windowWidth >= CottonBreakpoints.medium;
        final bottomPadding = showBottomNav ? 120.0 : 96.0;

        if (useGrid) {
          return GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPadding),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 480,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              mainAxisExtent: 176,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final encryptBox = items[index];
              return EncryptBoxTile(
                encryptBox: encryptBox,
                onTap: () => onDecryption(encryptBox),
              );
            },
          );
        }

        return ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: 8, bottom: bottomPadding),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final encryptBox = items[index];
            return EncryptBoxTile(
              encryptBox: encryptBox,
              onTap: () => onDecryption(encryptBox),
            );
          },
        );
      },
    );
    return PullToSync(child: list);
  }
}

