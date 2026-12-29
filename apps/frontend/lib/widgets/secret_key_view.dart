import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Shows the fingerprint of the account key on request. The key itself never
/// leaves secure storage.
class SecretKeyView extends HookConsumerWidget {
  const SecretKeyView({
    super.key,
    required this.fingerprint,
    this.alignEnd = false,
  });

  final String? fingerprint;

  /// Lines the key up with values on the end side of a label/value row.
  final bool alignEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final revealed = useState(false);
    final p = CottonPalette.of(context);
    final fingerprint = this.fingerprint;

    if (fingerprint == null) {
      return Text(
        l10n?.keyHiddenSafety ?? 'Hidden for safety',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
      );
    }

    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          revealed.value ? fingerprint : '•' * 16,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: p.textPrimary),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: alignEnd
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: IntrinsicWidth(
            child: CottonButton(
              label: revealed.value
                  ? (l10n?.hide ?? 'Hide')
                  : (l10n?.reveal ?? 'Reveal'),
              variant: CottonButtonVariant.text,
              height: 32,
              onPressed: () => revealed.value = !revealed.value,
            ),
          ),
        ),
      ],
    );
  }
}
