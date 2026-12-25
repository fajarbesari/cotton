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

    final (icon, label) = switch (state) {
      cottonThemeMode.light => (Icons.light_mode_rounded, l10n?.themeLight ?? 'Light'),
      cottonThemeMode.dark => (Icons.dark_mode_rounded, l10n?.themeDark ?? 'Dark'),
      cottonThemeMode.system => (Icons.brightness_auto_rounded, l10n?.themeSystem ?? 'System'),
    };

    return IconButton(
      tooltip: '${l10n?.themeLabel ?? 'Theme'}: $label',
      onPressed: onToggle,
      icon: Icon(icon),
    );
  }
}
