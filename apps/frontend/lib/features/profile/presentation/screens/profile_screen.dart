import 'package:cotton/features/cotton/providers/current_cipher_controller.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/features/profile/providers/current_theme_controller.dart';
import 'package:cotton/features/profile/presentation/widgets/setting_action_button.dart';
import 'package:cotton/features/profile/presentation/widgets/theme_toggle.dart';
import 'package:cotton/features/profile/presentation/widgets/username_profile.dart';
import 'package:cotton/l10n/app_localization.dart';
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
      body: const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: ChangeProfileImage()),
              SizedBox(height: 20),
              UserProfile(),
              SizedBox(height: 20),
              Preferences(),
              SizedBox(height: 24),
            ],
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
          _Row(label: l10n?.algorithmLabel ?? 'Algorithm', value: (encryptor.cipher as dynamic)?.name?.toString() ?? '-'),
          const SizedBox(height: 12),
          Divider(color: p.borderSubtle, height: 1),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(l10n?.encryptionKeyLabel ?? 'Encryption key', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textSecondary))),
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
    final name = theme.name == 'light' ? (l10n?.themeLight ?? 'Light') : (l10n?.themeDark ?? 'Dark');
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
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textSecondary))),
        Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600)),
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

    return InkWell(
      borderRadius: BorderRadius.circular(9999),
      onTap: () => showModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (context) => SizedBox(
          height: 360,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n?.profileTitle ?? 'Profile', style: Theme.of(context).textTheme.titleMedium),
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
      child: CircleAvatar(radius: 48, backgroundImage: state),
    );
  }
}

class ImageGridSelector extends HookConsumerWidget {
  const ImageGridSelector({super.key, required this.initialItem, required this.items, required this.onSelected});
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
            onTap: () { selected.value = av; onSelected(av); },
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                border: av == selected.value ? Border.all(color: p.primaryOnSurface, width: 2) : Border.all(color: p.borderSubtle),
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
