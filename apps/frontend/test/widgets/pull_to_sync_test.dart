import 'dart:async';

import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/pull_to_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Sync implements CottonSyncService {
  final results = <Completer<CottonSyncResult>>[];
  @override
  Future<CottonSyncResult> syncLatest() =>
      (results..add(Completer())).last.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Sync sync;

  /// Pulls down on content that is too short to scroll.
  Future<void> pull(WidgetTester tester) async {
    sync = _Sync();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PullToSync.fill(child: const Center(child: Text('empty'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(find.text('empty'), const Offset(0, 400), 1000);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('pulling down syncs and shows progress until it is done', (
    tester,
  ) async {
    await pull(tester);
    expect(sync.results, hasLength(1));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    sync.results.single.complete(const CottonSyncResult(pulled: 1));
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (result, message) in [
    (const CottonSyncResult(error: 'SocketException'), 'Sync failed'),
    (
      const CottonSyncResult(skipped: true, error: 'Not signed in'),
      'Not signed in to sync',
    ),
  ]) {
    testWidgets('says so when it did not work: ${result.error}', (tester) async {
      await pull(tester);
      sync.results.single.complete(result);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining(message),
        ),
        findsOneWidget,
      );
    });
  }
}
