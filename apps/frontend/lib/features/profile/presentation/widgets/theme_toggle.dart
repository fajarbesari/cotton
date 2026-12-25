import 'dart:async';
import 'package:cotton/features/profile/providers/current_theme_controller.dart';
import 'package:cotton/core/usesCase/theme_model.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ToggleTheme extends ConsumerWidget {
  const ToggleTheme({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentThemeControllerProvider);
    final notifier = ref.watch(currentThemeControllerProvider.notifier);
    final l10n = AppLocalizations.of(context);
    void onToggle() { unawaited(notifier.togleTheme()); }
    final isLight = state == cottonThemeMode.light;
    return IconButton(
      tooltip: l10n?.themeLabel ?? 'Theme',
      onPressed: onToggle,
      icon: Icon(isLight ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
    );
  }
}
