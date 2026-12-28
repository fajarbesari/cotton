import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/recycle_encryptbox_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Reloads everything that shows notes after a sync brought in changes from
/// another device. Watched by the app for as long as it runs.
final refreshAfterPullProvider = Provider<void>((ref) {
  final pulled = ref.watch(cottonSyncServiceProvider).pulledNotes.listen((_) {
    ref
      ..invalidate(encryptBoxCollectionControllerProvider)
      ..invalidate(recycleEncryptBoxControllerProvider)
      ..invalidate(dashboardControllerProvider)
      ..invalidate(currentNearestEncryptBoxControllerProvider);
  });
  ref.onDispose(pulled.cancel);
});
