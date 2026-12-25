import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/current_cipher_controller.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/features/profile/providers/current_theme_controller.dart';
import 'package:cotton/core/usesCase/theme_model.dart';
import 'package:cotton/features/profile/presentation/widgets/setting_action_button.dart';
import 'package:cotton/features/profile/presentation/widgets/theme_toggle.dart';
import 'package:cotton/features/profile/presentation/widgets/username_profile.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton/widgets/secret_key_view.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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
        const CottonSectionHeader(title: 'Sync'),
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
              Flexible(child: SecretKeyView(secretKey: encryptor.secretKey)),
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
      cottonThemeMode.light => l10n?.themeLight ?? 'Light',
      cottonThemeMode.dark => l10n?.themeDark ?? 'Dark',
      cottonThemeMode.system => l10n?.themeSystem ?? 'System',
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
        Text(value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: p.textPrimary, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class ChangeProfileImage extends ConsumerWidget {
  const ChangeProfileImage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(currentProfileImageProvider.notifier);
    final state = ref.watch(currentProfileImageProvider);
    final l10n = AppLocalizations.of(context);

    Future<void> openPicker() async {
      final width = MediaQuery.sizeOf(context).width;
      final isDesktop = width >= CottonBreakpoints.medium;
      final title = l10n?.profileTitle ?? 'Profile';

      if (isDesktop) {
        await showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 520),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(title,
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                          tooltip: l10n?.close ?? 'Close',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ImageGridSelector(
                        initialItem: state,
                        items: notifier.assets,
                        onSelected: (p0) => notifier.changeProfile(p0),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return;
      }

      await showModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (context) => SizedBox(
          height: 360,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Expanded(
                  child: ImageGridSelector(
                    initialItem: state,
                    items: notifier.assets,
                    onSelected: (p0) => notifier.changeProfile(p0),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(9999),
      onTap: openPicker,
      child: CircleAvatar(radius: 48, backgroundImage: state),
    );
  }
}

class ImageGridSelector extends HookConsumerWidget {
  const ImageGridSelector(
      {super.key,
      required this.initialItem,
      required this.items,
      required this.onSelected});
  final AssetImage initialItem;
  final List<AssetImage> items;
  final void Function(AssetImage) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = useState<AssetImage>(initialItem);
    final p = CottonPalette.of(context);
    return GridView.count(
      crossAxisCount: 3,
      children: [
        for (var av in items)
          GestureDetector(
            onTap: () {
              selected.value = av;
              onSelected(av);
            },
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                border: av == selected.value
                    ? Border.all(color: p.primaryOnSurface, width: 2)
                    : Border.all(color: p.borderSubtle),
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(backgroundImage: av),
            ),
          ),
      ],
    );
  }
}

class SyncPreferences extends HookConsumerWidget {
  const SyncPreferences({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = CottonPalette.of(context);
    final syncing = useState(false);
    final status = useState<String?>(null);

    Future<void> runSync() async {
      if (syncing.value) return;
      syncing.value = true;
      status.value = null;
      try {
        final result = await ref.read(cottonSyncServiceProvider).syncNowAuto();
        if (!context.mounted) return;
        if (result.skipped) {
          status.value = result.error ?? 'Sync skipped (no backend session).';
        } else if (result.ok) {
          status.value =
              'Sync complete (pushed ${result.pushed}, pulled ${result.pulled}).';
        } else {
          status.value = 'Sync failed. Will retry later.';
        }
      } catch (_) {
        if (context.mounted) {
          status.value = 'Sync failed. Will retry later.';
        }
      } finally {
        syncing.value = false;
      }
    }

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Local-first sync (ciphertext only). Your secret key never leaves this device.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  status.value ?? 'Sync runs automatically when possible.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: p.textSecondary),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: syncing.value ? null : runSync,
                child: Text(syncing.value ? 'Syncing...' : 'Sync now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

