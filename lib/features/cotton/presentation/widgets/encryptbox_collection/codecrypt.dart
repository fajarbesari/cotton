import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/core/static/border_radius.dart';
import 'package:cotton/core/static/spacing.dart';
import 'package:cotton/core/static/text_themize.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CodecryptView extends ConsumerWidget {
  const CodecryptView({super.key, required this.encryptBox});

  final EncryptBox encryptBox;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ElementSpacing.horizontal,
        vertical: ElementSpacing.vertical,
      ),
      decoration: BoxDecoration(
        color: context.tertiaryBackground,
        borderRadius: BorderRadius.circular(BorderRadiusX.inner),
      ),
      child: Row(
        spacing: ElementSpacing.horizontal,
        children: [
          Icon(Icons.code, color: context.onTertiaryBackground),
          Text(
            encryptBox.codecrypt.toString(),
            style: context.label?.copyWith(color: context.onSurface),
          ),
        ],
      ),
    );
  }
}
