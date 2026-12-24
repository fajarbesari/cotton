import 'package:flutter_test/flutter_test.dart';

import 'package:cotton_ui_example/main.dart';

void main() {
  testWidgets('Cotton example app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const CottonExampleApp());
    await tester.pump();

    expect(find.byType(CottonExampleApp), findsOneWidget);
  });
}
