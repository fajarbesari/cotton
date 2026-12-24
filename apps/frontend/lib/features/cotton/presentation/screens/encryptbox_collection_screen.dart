import 'package:cotton/features/cotton/presentation/widgets/encryptbox_collection/collection.dart';
import '../../../../core/static/text_themize.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class EncryptionBoxCollectionScreen extends HookConsumerWidget {
  const EncryptionBoxCollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void navigateToEncryptcotton() => context.push('/encryption/create');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Encryption',
          style: context.headlineLarge?.copyWith(color: context.onSurface),
        ),
        actions: [Recyclecotton()],
      ),
      body: SafeArea(child: CollectionView()),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: navigateToEncryptcotton,
        label: Text('Encrypt cotton'),
      ),
    );
  }
}

class Recyclecotton extends ConsumerWidget {
  const Recyclecotton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void navigateToRecycle() => context.push('/encryption/recycle');

    return IconButton(
      onPressed: navigateToRecycle,
      icon: Icon(Icons.recycling),
    );
  }
}
