import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/profile/domain/sync_status.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Pull down to fetch changes from other devices. [child] must scroll, also when
/// its content is short: give it [AlwaysScrollableScrollPhysics].
class PullToSync extends ConsumerWidget {
  const PullToSync({super.key, required this.child});

  /// For content that does not scroll itself, such as an empty state.
  PullToSync.fill({super.key, required Widget child})
    : child = LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        ),
      );

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() async {
      SyncStatus status;
      try {
        // Whatever it brings in shows up by itself, see refreshAfterPullProvider.
        status = SyncStatus.fromResult(
          await ref.read(cottonSyncServiceProvider).syncLatest(),
        );
      } catch (_) {
        status = const SyncFailed();
      }
      if (!context.mounted) return;
      final l10n =
          AppLocalizations.of(context) ??
          lookupAppLocalizations(const Locale('en'));
      final problem = switch (status) {
        SyncFailed() => l10n.syncFailedTitle,
        SyncSkipped(reason: SyncSkipReason.signedOut) => l10n.syncSignedOutTitle,
        SyncSkipped(reason: SyncSkipReason.session) => l10n.syncSessionTitle,
        SyncSkipped(reason: SyncSkipReason.key) => l10n.syncKeyTitle,
        _ => null,
      };
      if (problem != null) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(problem)));
      }
    }

    return RefreshIndicator(onRefresh: refresh, child: child);
  }
}
