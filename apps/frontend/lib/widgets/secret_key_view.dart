import 'package:cotton/core/utils/extensions_list.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:cryptography/cryptography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class SecretKeyView extends HookConsumerWidget {
  const SecretKeyView({
    super.key,
    required this.secretKey,
    this.alignEnd = false,
  });

  final SecretKey? secretKey;

  /// Lines the key up with values on the end side of a label/value row.
  final bool alignEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final revealed = useState(false);
    final p = CottonPalette.of(context);

    if (secretKey == null) {
      return Text(
        l10n?.keyHiddenSafety ?? 'Hidden for safety',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.textSecondary),
      );
    }

    return FutureBuilder<List<int>>(
      future: secretKey?.extractBytes(),
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Text(
            '...',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: p.textSecondary),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Text(
            l10n?.keyHiddenSafety ?? 'Hidden for safety',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: p.textSecondary),
          );
        }
        final value = snapshot.data!.formattedBase64Encode;
        final masked = '•' * 16;
        return Column(
          crossAxisAlignment:
              alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              revealed.value ? value : masked,
              maxLines: revealed.value ? 3 : 1,
              overflow: revealed.value ? TextOverflow.ellipsis : TextOverflow.clip,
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
      },
    );
  }
}
