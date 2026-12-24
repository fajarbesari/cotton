import 'package:crypnote/core/utils/extensions_date_time.dart';
import 'package:crypnote/features/crypnote/presentation/widgets/encryptbox_collection/pin_dialog.dart';
import 'package:crypnote/features/crypnote/providers/current_nearest_encryptbox_controller.dart';
import 'package:crypnote/features/crypnote/providers/decryption_controller.dart';
import 'package:crypnote/core/static/border_radius.dart';
import 'package:crypnote/core/static/spacing.dart';
import 'package:crypnote/core/static/text_themize.dart';
import 'package:crypnote/widgets/countdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class NearestElapsedCard extends ConsumerWidget {
  const NearestElapsedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentNearestEncryptBoxControllerProvider);

    void onTap() async {
      final encryptBox = state.encryptBox;
      if (encryptBox == null) return;

      final validated = await showDialog<bool>(
        context: context,
        builder: (context) => const PinDialogDecryption(),
      );

      if (validated == true && context.mounted) {
        ref.read(decryptionControllerProvider.notifier).decryption(encryptBox);
        context.push('/decryption');
      }
    }

    return Card.outlined(
      color: context.error,
      child: InkWell(
        borderRadius: BorderRadius.circular(BorderRadiusX.outter),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsetsGeometry.symmetric(
            horizontal: ElementSpacing.horizontal,
            vertical: ElementSpacing.vertical,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const NearTitle(),
              Row(
                children: [
                  const Expanded(flex: 3, child: NearRemain()),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ElementSpacing.horizontal,
                        vertical: ElementSpacing.vertical,
                      ),
                      child: const NearCodecrypt(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ElementSpacing.vertical),
              Text(
                'Ready to decrypt now. It will be erased when time is up.',
                style: context.label?.copyWith(color: context.onError),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NearTitle extends ConsumerWidget {
  const NearTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Text(
      'Nearest Decryption',
      style: context.titleSmall?.copyWith(
        color: context.onError,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class NearRemain extends ConsumerWidget {
  const NearRemain({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentNearestEncryptBoxControllerProvider);
    final scheduleAt = state.scheduleAt;

    if (scheduleAt == null) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ElementSpacing.vertical,
      children: [
        Row(
          spacing: ElementSpacing.horizontal,
          children: [
            Icon(Icons.access_time, size: 50, color: context.onError),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Countdown(
                  dateTime: scheduleAt,
                  style: context.titleLarge?.copyWith(
                    color: context.onError,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Before auto-erase',
                  style: context.titleLarge?.copyWith(
                    color: context.onError,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        Row(
          spacing: ElementSpacing.horizontal,
          children: [
            Icon(Icons.calendar_month, color: context.onError),
            Flexible(
              child: Text(
                'on ${scheduleAt.formattedDateMonth}',
                style: context.label?.copyWith(color: context.onError),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class NearCodecrypt extends ConsumerWidget {
  const NearCodecrypt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentNearestEncryptBoxControllerProvider);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ElementSpacing.horizontal,
        vertical: ElementSpacing.vertical,
      ),
      decoration: BoxDecoration(
        color: context.errorBackground,
        borderRadius: BorderRadius.circular(BorderRadiusX.inner),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.code, color: context.onErrorBackground),
          Center(
            child: Text(
              state.encryptBox?.codecrypt.toString() ?? '',
              style: context.titleLarge?.copyWith(
                color: context.onErrorBackground,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
