import 'dart:async';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/current_cipher_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:cotton/widgets/secret_key_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ModifyEncryptorScreen extends ConsumerWidget {
  const ModifyEncryptorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
          title:
              Text(l10n?.encryptionSettingsTitle ?? 'Encryption settings')),
      body: const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: PageBodyContainer(
            maxWidth: CottonLayout.maxFormWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SecurityWarning(),
                SizedBox(height: 16),
                EncryptorRadio(),
                SizedBox(height: 16),
                GenerateScreetKey(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SecurityWarning extends ConsumerWidget {
  const _SecurityWarning();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return CottonInlineAlert(
      type: CottonInlineAlertType.warning,
      title: l10n?.sensitiveSettings ?? 'Sensitive settings',
      message: l10n?.sensitiveKeyWarning ??
          'The algorithm applies to new notes. Notes you already have keep theirs, and still open.',
    );
  }
}

class EncryptorRadio extends ConsumerWidget {
  const EncryptorRadio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final state = ref.watch(currentCipherControllerProvider);
    final notifier = ref.read(currentCipherControllerProvider.notifier);

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n?.algorithmLabel ?? 'Algorithm',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
              l10n?.algorithmHelper ??
                  'The algorithm used to encrypt new notes.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: p.textSecondary)),
          const SizedBox(height: 12),
          // As wide as the card below, however few chips there are.
          const SizedBox(width: double.infinity),
          Wrap(
            spacing: 8,
            children: notifier.ciphers.map((e) {
              final selected = e == state.cipher?.name;
              return ChoiceChip(
                label: Text(e),
                selected: selected,
                onSelected: (_) => notifier.changeCipher(e),
                selectedColor: AppColors.primary.withValues(alpha: 0.16),
                labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? p.primaryOnSurface : p.textSecondary,
                    fontWeight: FontWeight.w600),
                side: BorderSide(
                    color: selected ? p.primaryOnSurface : p.borderSubtle),
                backgroundColor: p.surfaceDim,
                showCheckmark: false,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class GenerateScreetKey extends HookConsumerWidget {
  const GenerateScreetKey({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final state = ref.watch(currentCipherControllerProvider);
    final notifier = ref.read(currentCipherControllerProvider.notifier);

    Future<void> onGenerate() async {
      final confirm = await showCottonDialog<bool>(
        context: context,
        builder: (ctx) => CottonDialog(
          icon: Icons.key_rounded,
          isDanger: true,
          title: l10n?.generateKeyTitle ?? 'Generate a new encryption key?',
          message: l10n?.generateKeyBody ??
              'All your notes on this device will be locked with the new key. They still open as before.',
          secondaryLabel: l10n?.cancel ?? 'Cancel',
          primaryLabel: l10n?.generateNewKey ?? 'Generate new key',
          onSecondary: () => Navigator.pop(ctx, false),
          onPrimary: () => Navigator.pop(ctx, true),
        ),
      );
      if (confirm != true) return;
      await notifier.generateSecretKey();
      if (!context.mounted) return;
      final failed =
          ref.read(currentCipherControllerProvider).error != null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(failed
              ? l10n?.keyGenerateFailed ?? "Couldn't generate key. Try again."
              : l10n?.newKeyGenerated ?? 'New encryption key generated.')));
    }

    return CottonCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n?.encryptionKeyLabel ?? 'Encryption key',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            l10n?.keyDontShare ??
                'This key locks your notes on this device. It stays in secure storage, so Reveal shows only its fingerprint.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          SecretKeyView(fingerprint: state.keyFingerprint),
          const SizedBox(height: 12),
          CottonButton(
            label: l10n?.generateNewKey ?? 'Generate new key',
            variant: CottonButtonVariant.secondary,
            icon: Icons.refresh_rounded,
            isLoading: state.isLoading == true,
            onPressed: state.isLoading == true
                ? null
                : () {
                    unawaited(onGenerate());
                  },
          ),
        ],
      ),
    );
  }
}
