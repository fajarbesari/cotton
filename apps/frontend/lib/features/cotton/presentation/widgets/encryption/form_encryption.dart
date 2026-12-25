import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryption/importance_segmented.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryption/shcedule_picker.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class FormEncryption extends HookConsumerWidget {
  const FormEncryption({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.watch(
      textEditingControllerProvider(label: 'encryption'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CottonTextField(
          controller: controller,
          label: l10n?.secretNoteLabel ?? 'Secret note',
          hintText: l10n?.secretNoteHint ?? 'Write the note you want to keep safe...',
          helperText: l10n?.secretNoteHelper ?? 'Max 1000 characters.',
          maxLength: 1000,
          maxLines: 5,
          minLines: 4,
        ),
        const SizedBox(height: 20),
        const SchedulePicker(),
        const SizedBox(height: 20),
        const ImportanceLevelSegementedButton(),
      ],
    );
  }
}
