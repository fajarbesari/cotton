import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/collection.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class EncryptionBoxCollectionScreen extends HookConsumerWidget {
  const EncryptionBoxCollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void navigateToEncryptcotton() => context.push('/encryption/create');
    final showBottomNav =
        CottonLayout.showBottomNav(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.vaultTitle ?? 'Vault'),
        actions: const [Recyclecotton()],
      ),
      body: const SafeArea(
        child: PageBodyContainer(
          maxWidth: CottonLayout.maxPageWidth,
          padding: EdgeInsets.zero,
          child: CollectionView(),
        ),
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: showBottomNav ? 88 : 16),
        child: CottonFloatingActionButton(
          onPressed: navigateToEncryptcotton,
          icon: Icons.add_rounded,
          tooltip: l10n?.newNote ?? 'New note',
        ),
      ),
    );
  }
}

class Recyclecotton extends ConsumerWidget {
  const Recyclecotton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void navigateToRecycle() => context.push('/encryption/recycle');

    return IconButton(
      onPressed: navigateToRecycle,
      icon: const Icon(Icons.delete_outline_rounded),
      tooltip: l10n?.recycleBin ?? 'Recycle bin',
    );
  }
}
