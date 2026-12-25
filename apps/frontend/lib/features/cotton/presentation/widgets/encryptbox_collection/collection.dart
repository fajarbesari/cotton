import 'package:cotton/features/cotton/providers/decryption_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/encryptbox_tile.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/pin_dialog.dart';
import 'package:cotton/l10n/app_localization.dart';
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
    final notifier = ref.watch(decryptionControllerProvider.notifier);
    final validated = useState<bool?>(null);
    final l10n = AppLocalizations.of(context);

    Future<void> onDecryption(EncryptBox encryptBox) async {
      validated.value = await showDialog<bool>(
        context: context,
        builder: (context) => const PinDialogDecryption(),
      );

      if (validated.value == true && context.mounted) {
        notifier.decryption(encryptBox);
        context.push('/decryption');
      }
    }

    final items = collection.encryptBoxCollection;
    if (items == null || items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: CottonEmptyState(
            icon: Icons.shield_outlined,
            title: l10n?.emptycollection ?? 'No encrypted notes yet',
            message: l10n?.trustLocalEncrypted ?? 'Encrypted and stored on this device.',
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 120),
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
}
