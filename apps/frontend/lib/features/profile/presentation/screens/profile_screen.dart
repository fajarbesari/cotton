import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/current_cipher_controller.dart';
import 'package:cotton/features/profile/providers/current_theme_controller.dart';
import 'package:cotton/core/usesCase/theme_model.dart';
import 'package:cotton/features/profile/presentation/widgets/change_profile_image.dart';
import 'package:cotton/features/profile/presentation/widgets/setting_action_button.dart';
import 'package:cotton/features/profile/presentation/widgets/sync_preferences.dart';
import 'package:cotton/features/profile/presentation/widgets/theme_toggle.dart';
import 'package:cotton/features/profile/presentation/widgets/username_profile.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton/widgets/secret_key_view.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.profileTitle ?? 'Profile'),
        actions: const [ToggleTheme(), SettingActionButton()],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: PageBodyContainer(
            maxWidth: CottonLayout.maxPageWidth,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= CottonBreakpoints.medium;
                final left = const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: ChangeProfileImage()),
                    SizedBox(height: 20),
                    UserProfile(),
                  ],
                );
                final right = const Preferences();

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: left),
                      const SizedBox(width: 24),
                      Expanded(flex: 7, child: right),
                    ],
                  );
                }

                return const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: ChangeProfileImage()),
                    SizedBox(height: 20),
                    UserProfile(),
                    SizedBox(height: 20),
                    Preferences(),
                    SizedBox(height: 24),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class Preferences extends ConsumerWidget {
  const Preferences({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonSectionHeader(title: l10n?.securitySection ?? 'Security'),
        const SizedBox(height: 12),
        const EncryptorPreferences(),
        const SizedBox(height: 20),
        CottonSectionHeader(title: l10n?.appSection ?? 'App'),
        const SizedBox(height: 12),
        const ThemePreferences(),
        const SizedBox(height: 20),
        CottonSectionHeader(title: l10n?.syncSection ?? 'Sync'),
        const SizedBox(height: 12),
        const SyncPreferences(),
      ],
    );
  }
}

class EncryptorPreferences extends ConsumerWidget {
  const EncryptorPreferences({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final encryptor = ref.watch(currentCipherControllerProvider);

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _Row(
            label: l10n?.algorithmLabel ?? 'Algorithm',
            value: encryptor.cipher?.name ?? '-',
          ),
          const SizedBox(height: 12),
          Divider(color: p.borderSubtle, height: 1),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: Text(l10n?.encryptionKeyLabel ?? 'Encryption key',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: p.textSecondary))),
              const SizedBox(width: 12),
              Expanded(
                child: SecretKeyView(
                  fingerprint: encryptor.keyFingerprint,
                  alignEnd: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ThemePreferences extends ConsumerWidget {
  const ThemePreferences({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = ref.watch(currentThemeControllerProvider);
    final name = switch (theme) {
      CottonThemeMode.light => l10n?.themeLight ?? 'Light',
      CottonThemeMode.dark => l10n?.themeDark ?? 'Dark',
      CottonThemeMode.system => l10n?.themeSystem ?? 'System',
    };
    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: _Row(label: l10n?.themeLabel ?? 'Theme', value: name),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Row(
      children: [
        Expanded(
            child: Text(label,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: p.textSecondary))),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: p.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
