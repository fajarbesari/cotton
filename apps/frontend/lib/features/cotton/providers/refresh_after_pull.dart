import 'dart:async';

import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/providers/recycle_encryptbox_controller.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// How often the app looks for changes from other devices while it is open.
const _syncInterval = Duration(seconds: 30);

/// Reloads what a sync changed: notes, and the PIN, name and avatar. Also when
/// someone comes back to the app, as another browser tab may have changed the
/// notes. Looks for changes from other devices then and, while the app is
/// visible, every [_syncInterval]. Watched by the app for as long as it runs.
final refreshAfterPullProvider = Provider<void>((ref) {
  final sync = ref.watch(cottonSyncServiceProvider);
  void reload() => ref
    ..invalidate(encryptBoxCollectionControllerProvider)
    ..invalidate(recycleEncryptBoxControllerProvider)
    ..invalidate(dashboardControllerProvider)
    ..invalidate(currentNearestEncryptBoxControllerProvider);

  final pulled = [
    sync.pulledNotes.listen((_) => reload()),
    sync.pulledSettings.listen(
      (_) => ref
        ..invalidate(currentUserControllerProvider)
        ..invalidate(currentProfileImageProvider),
    ),
    // Nobody wants to be reminded of a note they deleted elsewhere.
    sync.removedNotes.listen(
      (id) => unawaited(
        ref.read(osNotificationServiceProvider).cancelForEncryptBoxId(id),
      ),
    ),
  ];

  Timer? timer;
  void start() {
    timer?.cancel();
    timer = Timer.periodic(
      _syncInterval,
      (_) => unawaited(sync.syncNowAuto()),
    );
  }

  start();
  final lifecycle = AppLifecycleListener(
    onShow: start,
    onHide: () => timer?.cancel(),
    onResume: () {
      if (kIsWeb) {
        unawaited(ref.read(authStateControllerProvider.notifier).followOtherTabs());
      }
      reload();
      sync.scheduleSync();
    },
  );
  ref
    ..onDispose(() {
      timer?.cancel();
      for (final subscription in pulled) {
        unawaited(subscription.cancel());
      }
    })
    ..onDispose(lifecycle.dispose);
});
