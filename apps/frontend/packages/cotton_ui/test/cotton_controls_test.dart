import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> show(WidgetTester tester, Widget child, {Size? size}) async {
    tester.view
      ..physicalSize = size ?? const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CottonTheme.light,
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('CottonPinInput', () {
    testWidgets('reports all seven digits, also when typed at once', (
      tester,
    ) async {
      final done = <String>[];
      await show(tester, CottonPinInput(length: 7, onCompleted: done.add));
      await tester.enterText(find.byType(TextField), '123456');
      expect(done, isEmpty);
      await tester.enterText(find.byType(TextField), '1234567');
      expect(done, ['1234567']);
    });

    testWidgets('accepts digits only, and no more than its length', (
      tester,
    ) async {
      final done = <String>[];
      await show(tester, CottonPinInput(length: 7, onCompleted: done.add));
      await tester.enterText(find.byType(TextField), '12a34-567 89');
      expect(done, ['1234567']);
    });

    testWidgets('says when Enter is pressed', (tester) async {
      final sent = <String>[];
      await show(tester, CottonPinInput(length: 7, onSubmitted: sent.add));
      await tester.enterText(find.byType(TextField), '1234567');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(sent, ['1234567']);
    });

    testWidgets('fits a narrow dialog', (tester) async {
      await show(
        tester,
        const SizedBox(width: 220, child: CottonPinInput(length: 7)),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CottonPinInput)).width, 220);
    });

    testWidgets('can be cleared from outside', (tester) async {
      final digits = TextEditingController();
      addTearDown(digits.dispose);
      await show(tester, CottonPinInput(length: 7, controller: digits));
      await tester.enterText(find.byType(TextField), '1234567');
      await tester.pump();
      expect(find.text('•'), findsNWidgets(7));
      digits.clear();
      await tester.pump();
      expect(find.text('•'), findsNothing);
    });
  });

  group('CottonButtonPair', () {
    CottonButtonPair pair(String label) => CottonButtonPair(
          secondary: CottonButton(
            label: 'Cancel',
            variant: CottonButtonVariant.secondary,
            onPressed: () {},
          ),
          primary: CottonButton(label: label, onPressed: () {}),
        );

    testWidgets('short labels sit side by side', (tester) async {
      await show(tester, SizedBox(width: 320, child: pair('Move')));
      expect(
        tester.getCenter(find.text('Move')).dy,
        tester.getCenter(find.text('Cancel')).dy,
      );
    });

    testWidgets('a long label gets the full width instead of being cut off', (
      tester,
    ) async {
      await show(
        tester,
        SizedBox(width: 340, child: pair('Delete permanently')),
      );
      final long = find.text('Delete permanently');
      expect(
        tester.getCenter(long).dy,
        lessThan(tester.getCenter(find.text('Cancel')).dy),
      );
    });
  });

  testWidgets('CottonDialog scrolls when there is little room', (tester) async {
    await show(
      tester,
      CottonDialog(
        icon: Icons.lock_outline_rounded,
        title: 'Enter PIN',
        message: 'Enter your 7-digit PIN to unlock this encrypted note. ' * 3,
        secondaryLabel: 'Cancel',
      ),
      size: const Size(320, 220),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long button label shrinks instead of being cut off', (
    tester,
  ) async {
    await show(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: SizedBox(
          width: 260,
          child: CottonButton(label: 'Delete permanently', onPressed: () {}),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getRect(find.byType(FittedBox)).width, lessThanOrEqualTo(212));
  });

  testWidgets('the bottom bar fits text at twice the size', (tester) async {
    await show(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: CottonBottomNavBar(
          currentIndex: 0,
          onTap: (_) {},
          items: const [
            CottonNavItem(icon: Icons.home, label: 'Home'),
            CottonNavItem(icon: Icons.shield, label: 'Vault'),
            CottonNavItem(icon: Icons.person, label: 'Profile'),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('buttons are announced apart from the text around them', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      Column(
        children: [
          const Text('Encryption key'),
          CottonButton(
            label: 'Reveal',
            variant: CottonButtonVariant.text,
            onPressed: () {},
          ),
        ],
      ),
    );
    expect(
      tester.getSemantics(find.text('Reveal')),
      isSemantics(
        label: 'Reveal',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });
}
