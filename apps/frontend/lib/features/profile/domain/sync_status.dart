import 'package:cotton/core/services/cotton_sync_service.dart';

/// Why a sync did nothing, as far as [CottonSyncResult] tells.
enum SyncSkipReason {
  /// No reason given: another sync was running.
  unspecified,

  /// This device has no session, for example because the account was created
  /// offline. Only a login starts one.
  signedOut,

  /// The session could not be renewed: offline, or rejected by the server.
  session,

  /// The account key is not unlocked on this device; the next login does that.
  key,
}

/// What the sync card shows.
sealed class SyncStatus {
  const SyncStatus();

  factory SyncStatus.fromResult(CottonSyncResult result) {
    if (result.skipped) {
      // The service only has these texts to tell the reasons apart. An unknown
      // one falls back to the general message; it is never shown as is.
      final error = result.error ?? '';
      return SyncSkipped(
        error.startsWith('Encryption key unavailable')
            ? SyncSkipReason.key
            : error.startsWith('Not signed in')
            ? SyncSkipReason.signedOut
            : error.startsWith('No backend session')
            ? SyncSkipReason.session
            : SyncSkipReason.unspecified,
      );
    }
    if (!result.ok) return const SyncFailed();
    return SyncDone(
      pushed: result.pushed,
      pulled: result.pulled,
      conflicts: result.conflicts,
    );
  }
}

/// No manual sync since the screen was opened.
class SyncIdle extends SyncStatus {
  const SyncIdle();
}

class SyncRunning extends SyncStatus {
  const SyncRunning();
}

class SyncDone extends SyncStatus {
  const SyncDone({this.pushed = 0, this.pulled = 0, this.conflicts = 0});

  final int pushed;
  final int pulled;
  final int conflicts;
}

class SyncSkipped extends SyncStatus {
  const SyncSkipped(this.reason);

  final SyncSkipReason reason;
}

class SyncFailed extends SyncStatus {
  const SyncFailed();
}
