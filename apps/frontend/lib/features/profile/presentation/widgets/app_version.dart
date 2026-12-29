import 'dart:async';

import 'package:cotton/core/utils/extensions_build_context.dart';
import 'package:cotton/features/profile/presentation/widgets/profile_row.dart';
import 'package:cotton/features/profile/providers/app_update.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The installed version, and the newer one when there is one. Shows nothing
/// where the app does not update by installing an APK.
class AppVersion extends HookConsumerWidget {
  const AppVersion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final check = ref.watch(appUpdateProvider);
    void again() => ref.invalidate(appUpdateProvider);
    // The profile screen stays open behind the other tabs, so look again when
    // the user comes back to the app.
    useOnAppLifecycleStateChange((_, state) {
      if (state == AppLifecycleState.resumed) again();
    });

    final update = check.value;
    if (update == null) return const SizedBox.shrink();
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('en'));
    final p = CottonPalette.of(context);
    final (:name, :build) = update.installed;

    Future<void> download(Uri url) async {
      final opened = await ref.read(appInfoServiceProvider).open(url);
      if (!opened && context.mounted) {
        context.showSnackBar(l10n.updateOpenFailed('$url'));
      }
    }

    Widget note(String text) => Text(
      text,
      style: AppTypography.caption.copyWith(color: p.textSecondary),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: CottonCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileRow(label: l10n.versionLabel, value: '$name ($build)'),
            ...switch (update.status) {
              UpdateStatus.available => [
                const SizedBox(height: 12),
                CottonInlineAlert(
                  title: l10n.updateAvailableTitle,
                  message: l10n.updateAvailableBody(
                    '${update.latest!.version} (${update.latest!.build})',
                  ),
                  action: CottonButton(
                    label: l10n.downloadUpdate,
                    icon: Icons.download_rounded,
                    height: 48,
                    expand: true,
                    onPressed: () => unawaited(download(update.latest!.url)),
                  ),
                ),
              ],
              UpdateStatus.upToDate => [
                const SizedBox(height: 4),
                note(l10n.appUpToDate),
              ],
              UpdateStatus.failed => [
                Row(
                  children: [
                    Expanded(child: note(l10n.updateCheckFailed)),
                    TextButton(
                      onPressed: check.isLoading ? null : again,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ],
              UpdateStatus.unknown => const [],
            },
          ],
        ),
      ),
    );
  }
}
