import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/providers/cotton_api_client_provider.dart';
import 'package:cotton/features/profile/presentation/widgets/app_version.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('cotton/app');
  late List<Object?> opened;
  late bool opens;
  late List<String> asked;

  setUp(() {
    opened = [];
    opens = true;
    asked = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'version') return {'name': '1.0.0', 'build': 5};
      opened.add(call.arguments);
      return opens;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  http.Response release(int build) => http.Response(
    jsonEncode({
      'version': '1.1.0',
      'build': build,
      'url': '/downloads/cotton.apk?v=$build',
    }),
    200,
  );

  Future<void> open(
    WidgetTester tester,
    http.Response Function() answer,
  ) async {
    final api = CottonApiClient(
      baseUrl: 'https://cotton.example',
      client: MockClient((request) async {
        asked.add('${request.url}');
        return answer();
      }),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cottonApiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: CottonTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AppVersion()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('a newer app can be downloaded', (tester) async {
    await open(tester, () => release(6));
    expect(asked, ['https://cotton.example/api/app/android/latest']);
    expect(find.text('1.0.0 (5)'), findsOneWidget);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('1.1.0 (6)'), findsOneWidget);
    await tester.tap(find.text('Download update'));
    await tester.pumpAndSettle();
    expect(opened, ['https://cotton.example/downloads/cotton.apk?v=6']);
    expect(find.byType(SnackBar), findsNothing);

    opens = false;
    await tester.tap(find.text('Download update'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't open the download"), findsOneWidget);
  }, variant: android);

  testWidgets('the same or an older app is no update', (tester) async {
    for (final build in [5, 4]) {
      await open(tester, () => release(build));
      expect(find.text('You have the latest version.'), findsOneWidget);
      expect(find.text('Update available'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  }, variant: android);

  testWidgets('a server without an app to offer shows only the version', (
    tester,
  ) async {
    // 401: a server from before the question.
    for (final status in [404, 401]) {
      await open(tester, () => http.Response('{"error":"x"}', status));
      expect(find.text('1.0.0 (5)'), findsOneWidget);
      expect(find.byType(Text), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox());
    }
  }, variant: android);

  testWidgets('a failed check can be repeated', (tester) async {
    var online = false;
    await open(
      tester,
      () => online ? release(6) : throw http.ClientException('offline'),
    );
    expect(find.text("Couldn't check for updates."), findsOneWidget);
    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
  }, variant: android);

  testWidgets('coming back to the app checks again', (tester) async {
    var build = 5;
    await open(tester, () => release(build));
    expect(find.text('Update available'), findsNothing);
    build = 6;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    // Two frames: one asks, the next has the answer.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Update available'), findsOneWidget);
  }, variant: android);

  testWidgets('other platforms do not ask and show nothing', (tester) async {
    await open(tester, () => release(6));
    expect(asked, isEmpty);
    expect(find.byType(Text), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
