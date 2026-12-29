import 'dart:async';

import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/recycle_encryptbox_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Reloads everything that shows notes after a sync brought in changes from
/// another device, and when someone comes back to the app: another browser tab
/// may have changed the notes, and another device may have as well. Watched by
/// the app for as long as it runs.
final refreshAfterPullProvider = Provider<void>((ref) {
  final sync = ref.watch(cottonSyncServiceProvider);
  void reload() => ref
    ..invalidate(encryptBoxCollectionControllerProvider)
    ..invalidate(recycleEncryptBoxControllerProvider)
    ..invalidate(dashboardControllerProvider)
    ..invalidate(currentNearestEncryptBoxControllerProvider);

  final pulled = sync.pulledNotes.listen((_) => reload());
  final lifecycle = AppLifecycleListener(
    onResume: () {
      if (kIsWeb) {
        unawaited(ref.read(authStateControllerProvider.notifier).followOtherTabs());
      }
      reload();
      sync.scheduleSync();
    },
  );
  ref
    ..onDispose(pulled.cancel)
    ..onDispose(lifecycle.dispose);
});
