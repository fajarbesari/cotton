import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/providers/current_encryption_controller.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryption/create_encryption_button.dart';
import 'package:cotton/features/cotton/presentation/widgets/encryption/form_encryption.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import '../../../../core/utils/extensions_build_context.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CreateCottonScreen extends ConsumerWidget {
  const CreateCottonScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    ref.listen(currentEncryptionControllerProvider, (previous, value) {
      // The state also changes for other reasons, such as a new priority.
      if (value.encryptBox != null &&
          value.encryptBox != previous?.encryptBox) {
        context.showSnackBar(
            l10n?.noteEncryptedSuccess ?? 'Note encrypted successfully.');
      }
      if (value.error != null && value.error != previous?.error) {
        context.showSnackBar(
            l10n?.noteEncryptFailed ?? "Couldn't encrypt note. Try again.");
      }
    });

    return Scaffold(
      appBar: AppBar(
          title: Text(l10n?.createEncryptedNoteTitle ?? 'Create encrypted note')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: PageBodyContainer(
            maxWidth: CottonLayout.maxFormWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CottonInlineAlert(
                  type: CottonInlineAlertType.info,
                  message: l10n?.createNoteTrust ??
                      'Your note is encrypted on this device before it is saved or synced.',
                ),
                const SizedBox(height: 16),
                const FormEncryption(),
                const SizedBox(height: 24),
                const EncryptionButton(),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
