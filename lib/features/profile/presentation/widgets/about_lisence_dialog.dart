import 'package:crypnote/core/controllers/current_language_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class AboutAndLisenceDialog extends ConsumerWidget {
  const AboutAndLisenceDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);

    return AboutDialog(
      applicationName: lang?.applicationName ?? 'Crypnote',
      applicationVersion: lang?.applicationVersion ?? '1.0.0',
      applicationLegalese:
          lang?.applicationLegalese ?? '© 2026 Crypnote. All rights reserved.',
      applicationIcon: Image.asset(
        'assets/images/splash.png',
        width: 100,
        height: 100,
      ),
    );
  }
}
