import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/presentation/utils/importance_label.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import '../../providers/decryption_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class DecryptionScreen extends HookConsumerWidget {
  const DecryptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(decryptionControllerProvider);
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);

    void onBack() => context.pop();

    // The state is reset as soon as the screen is left, by any route. What was
    // shown is kept here so it does not turn into an error on the way out.
    final shown = useRef<DecryptionState?>(null);
    if (state.decryptedCotton != null) shown.value = state;
    final note = shown.value?.decryptedCotton;
    final box = shown.value?.encryptBox;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ref.invalidate(decryptionControllerProvider);
      },
      child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onBack),
        title: Text(l10n?.decryptedNoteTitle ?? 'Unlocked note'),
      ),
      body: SafeArea(
        child: note == null && state.isLoading == true
            ? const Center(child: CircularProgressIndicator())
            : note == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: CottonLayout.maxFormWidth),
                        child: CottonInlineAlert(
                          type: CottonInlineAlertType.error,
                          title: l10n?.couldNotUnlockNote ??
                              "Couldn't unlock this note.",
                          message: state.isKeyMissing
                              ? l10n?.noteKeyMissingBody ??
                                  'The key for this note is no longer on this device. If the note was synced, it comes back after the next sync.'
                              : l10n?.couldNotUnlockNoteBody ??
                                  'Please go back and try again.',
                          action: CottonButton(
                            label: l10n?.closeAction ?? 'Close',
                            variant: CottonButtonVariant.secondary,
                            onPressed: onBack,
                          ),
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: PageBodyContainer(
                      maxWidth: CottonLayout.maxFormWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CottonInlineAlert(
                            type: CottonInlineAlertType.success,
                            message: l10n?.decryptedNoteBanner ??
                                'This note was unlocked locally on your device.',
                          ),
                          const SizedBox(height: 16),
                          CottonSectionHeader(
                              title: l10n?.noteContent ?? 'Note content'),
                          const SizedBox(height: 12),
                          CottonCard(
                            padding: const EdgeInsets.all(16),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: 140,
                                minWidth: double.infinity,
                              ),
                              // Browsers get selectable text as a disabled
                              // text box without its content, which screen
                              // readers skip.
                              child: Semantics(
                                label: kIsWeb ? note.body : null,
                                excludeSemantics: kIsWeb,
                                child: SelectableText(
                                  note.body,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        color: p.textPrimary,
                                        height: 1.5,
                                      ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          CottonSectionHeader(
                              title: l10n?.details ?? 'Details'),
                          const SizedBox(height: 12),
                          CottonCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                _MetaRow(
                                  icon: Icons.calendar_today_rounded,
                                  label: l10n?.encryptedOnLabel ?? 'Encrypted on',
                                  value: note.createdAt?.formattedDateMonth ?? '-',
                                ),
                                const SizedBox(height: 12),
                                _MetaRow(
                                  icon: Icons.star_outline_rounded,
                                  label: l10n?.priorityLabel ?? 'Priority',
                                  value: note.importanceLevel.label(l10n),
                                ),
                                const SizedBox(height: 12),
                                _MetaRow(
                                  icon: Icons.shield_outlined,
                                  label: l10n?.algorithmLabel ?? 'Algorithm',
                                  value: box?.algorithm ?? '-',
                                ),
                                const SizedBox(height: 12),
                                _MetaRow(
                                  icon: Icons.tag_rounded,
                                  label: l10n?.noteIdShort ?? 'Note ID',
                                  value: box?.codecrypt.toString() ?? '-',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          CottonButton(
                            label: l10n?.closeAction ?? 'Close',
                            variant: CottonButtonVariant.secondary,
                            expand: true,
                            onPressed: onBack,
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: p.primaryOnSurface),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: p.textSecondary)),
        ),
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
