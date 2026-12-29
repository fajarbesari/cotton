import 'package:cotton/features/profile/presentation/widgets/image_grid_selector.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('screen readers can activate a preset', (tester) async {
    final handle = tester.ensureSemantics();
    const presets = [
      AssetImage('assets/images/logo.png'),
      AssetImage('assets/images/other.png'),
    ];
    final chosen = <ImageProvider>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ImageGridSelector(
              items: presets,
              initialItem: presets.first,
              onSelected: chosen.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    tester.takeException(); // The second image does not exist.

    final second = find.bySemanticsLabel('Preset avatar 2');
    expect(tester.getSemantics(second), isSemantics(hasTapAction: true));
    tester.semantics.tap(find.semantics.byLabel('Preset avatar 2'));
    await tester.pump();
    expect(chosen, [presets.last]);
    handle.dispose();
  });
}
