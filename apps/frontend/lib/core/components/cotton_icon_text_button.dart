import 'package:cotton/core/static/spacing.dart';
import 'package:cotton/core/static/text_themize.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CottonIconTextButton extends ConsumerWidget {
  const CottonIconTextButton({
    super.key,
    required this.onPressed,
    required this.label,
    required this.icon,
  });

  final VoidCallback? onPressed;
  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 60,
      child: ElevatedButton(
        onPressed: onPressed,
        child: Row(
          spacing: ElementSpacing.horizontal,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            Text(label, style: context.titleLarge),
          ],
        ),
      ),
    );
  }
}
