import 'package:cotton/core/providers/cotton_api_client_provider.dart';
import 'package:cotton/services/app_info_service.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

typedef InstalledApp = ({String name, int build});
typedef AppRelease = ({String version, int build, Uri url});

enum UpdateStatus {
  /// The server has a newer app.
  available,
  upToDate,

  /// The server does not offer an app.
  unknown,

  /// The server could not be asked.
  failed,
}

/// The installed app, compared with the newest one on the server.
class AppUpdate {
  const AppUpdate(this.installed, {this.latest, this.failed = false});

  final InstalledApp installed;
  final AppRelease? latest;
  final bool failed;

  UpdateStatus get status => switch (latest) {
    _ when failed => UpdateStatus.failed,
    null => UpdateStatus.unknown,
    final latest when latest.build > installed.build => UpdateStatus.available,
    _ => UpdateStatus.upToDate,
  };
}

final appInfoServiceProvider = Provider((_) => const AppInfoService());

/// Null where the app does not update by installing an APK, such as the web.
final appUpdateProvider = FutureProvider.autoDispose<AppUpdate?>((ref) async {
  final api = ref.watch(cottonApiClientProvider);
  final installed = await ref.watch(appInfoServiceProvider).version();
  if (installed == null) return null;
  try {
    return AppUpdate(installed, latest: await api.latestAndroidApp());
  } catch (e) {
    debugPrint('[Cotton] update check failed: ${e.runtimeType}');
    return AppUpdate(installed, failed: true);
  }
});
