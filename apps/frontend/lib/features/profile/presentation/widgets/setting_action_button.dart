import 'dart:async';
import 'package:cotton/features/cotton/presentation/screens/modify_encryptor_screen.dart';
import 'package:cotton/features/profile/presentation/screens/modify_profile_screen.dart';
import 'package:cotton/features/profile/presentation/widgets/about_lisence_dialog.dart';
import 'package:cotton/features/profile/presentation/widgets/logout_dialog.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

enum SettingPopMenuItem { modifyProfile, changeEncryptor, about, logout }

extension _SettingPopMenuItemX on SettingPopMenuItem {
  String label(AppLocalizations? l10n) => switch (this) {
        SettingPopMenuItem.modifyProfile => l10n?.editProfile ?? 'Edit profile',
        SettingPopMenuItem.changeEncryptor => l10n?.encryptionSettingsTitle ?? 'Encryption settings',
        SettingPopMenuItem.about => l10n?.aboutCotton ?? 'About Cotton',
        SettingPopMenuItem.logout => l10n?.signOut ?? 'Sign out',
      };

  void onPressedItem(BuildContext context) {
    switch (this) {
      case SettingPopMenuItem.modifyProfile:
        unawaited(context.push('/profile/modifyProfile'));
      case SettingPopMenuItem.changeEncryptor:
        unawaited(context.push('/profile/modifyEncryptor'));
      case SettingPopMenuItem.about:
        unawaited(showDialog(
          context: context,
          useRootNavigator: false,
          builder: (context) => const AboutAndLisenceDialog(),
        ));
      case SettingPopMenuItem.logout:
        unawaited(showDialog(
          context: context,
          useRootNavigator: false,
          builder: (context) => const LogoutDialog(),
        ));
    }
  }
}

class SettingActionButton extends ConsumerWidget {
  const SettingActionButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<SettingPopMenuItem>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (e) => e.onPressedItem(context),
      itemBuilder: (context) => SettingPopMenuItem.values
          .map((e) => PopupMenuItem(value: e, child: Text(e.label(l10n))))
          .toList(),
    );
  }
}
