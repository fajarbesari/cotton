import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/cotton/providers/current_nearest_encryptbox_controller.dart';
import 'package:cotton/features/dashboard/domain/models/dashboard_model.dart';
import 'package:cotton/features/dashboard/presentation/widgets/card_dashboard.dart';
import 'package:cotton/features/dashboard/presentation/widgets/near_waiting_card.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

class _Boxes implements EncryptBoxRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cottons implements CottonRepository {
  @override
  Future<List<Cotton>> getById(int userId) async => [
    for (final level in ImportanceLevel.values)
      Cotton(
        id: const Uuid().v8obj(),
        userId: userId,
        body: 'x',
        importanceLevel: level,
      ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

EncryptBox _box(DateTime scheduleAt) => EncryptBox(
  id: 1,
  algorithm: 'AesGcm',
  userId: 1,
  codecrypt: 600,
  cipherText: const [1],
  nonce: const [1],
  mac: const [1],
  secretKey: const [1],
  scheduleAt: scheduleAt,
);

void main() {
  setUp(() async {
    await locator.reset();
    locator.registerSingleton<EncryptBoxRepository>(_Boxes());
    locator.registerSingleton<CottonRepository>(_Cottons());
    locator.registerSingleton<DashboardModel>(DashboardModel());
    locator.registerSingleton<NearestEncryptBoxModel>(NearestEncryptBoxModel());
  });
  tearDown(() => locator.reset());

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double width = 360,
    double textScale = 1,
    Locale locale = const Locale('en'),
    EncryptBox? nearest,
  }) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardControllerProvider.overrideWithBuild(
            (_, _) => const DashboardState(
              amount: 12,
              waiting: 3,
              destroyed: 4,
              importance: 5,
              hasLoaded: true,
            ),
          ),
          currentNearestEncryptBoxControllerProvider.overrideWithBuild(
            (_, _) => NearestEncryptBoxState(encryptBox: nearest),
          ),
        ],
        child: MaterialApp(
          theme: CottonTheme.light,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 900),
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final width in [320.0, 360.0, 411.0, 800.0, 1200.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('the four totals are visible at $width dp, text x$scale', (
        tester,
      ) async {
        await show(
          tester,
          const DashboardGrid(),
          width: width,
          textScale: scale,
        );

        expect(tester.takeException(), isNull);
        for (final value in ['12', '3', '4', '5']) {
          expect(find.text(value), findsOneWidget);
          expect(tester.getSize(find.text(value)).height, greaterThan(0));
        }
        // Screen readers get them too.
        final semantics = tester.ensureSemantics();
        await tester.pump();
        expect(find.bySemanticsLabel(RegExp('12')), findsOneWidget);
        semantics.dispose();
      });
    }
  }

  test('high and critical notes count as important', () async {
    expect(await DashboardModel().importance(1), 2);
  });

  testWidgets('a scheduled note says when it can first be opened', (
    tester,
  ) async {
    // It expires at 22:09, so it can be opened from 22:04.
    final schedule = DateTime(2099, 12, 28, 22, 9);
    await show(tester, const NearestWaitingCard(), nearest: _box(schedule));

    expect(find.textContaining('10:04:00 PM'), findsOneWidget);
    expect(find.textContaining('10:09:00 PM'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
