import 'dart:async';
import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/profile/domain/sync_status.dart';
import 'package:cotton/features/profile/presentation/widgets/sync_preferences.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActivityIndicator;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class _Sync implements CottonSyncService {
  var pending = Completer<CottonSyncResult>();
  var calls = 0;

  @override
  Future<CottonSyncResult> syncNowAuto() {
    calls++;
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthModel implements AuthModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthStateController {
  var logouts = 0;

  @override
  AuthState build() => const AuthState(isAuthenticated: true);

  @override
  Future<void> logout() async => logouts++;
}

class _Storage implements SecureStorage {
  _Storage(this.store);
  final Map<String, String> store;

  @override
  Future<String?> read(String key) async => store[key];
  @override
  Future<bool> save(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Database implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _states = <String, SyncStatus>{
  'idle': SyncIdle(),
  'running': SyncRunning(),
  'done': SyncDone(pushed: 3, pulled: 2),
  'unchanged': SyncDone(),
  'conflicts': SyncDone(pushed: 1200, pulled: 3400, conflicts: 2),
  'skipped': SyncSkipped(SyncSkipReason.unspecified),
  'signed out': SyncSkipped(SyncSkipReason.signedOut),
  'session': SyncSkipped(SyncSkipReason.session),
  'key': SyncSkipped(SyncSkipReason.key),
  'failed': SyncFailed(),
};

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 328,
  double textScale = 1,
  bool dark = false,
  bool disableAnimations = false,
  bool reduceMotion = false,
  String locale = 'en',
}) async {
  tester.view
    ..physicalSize = const Size(1200, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? CottonTheme.dark : CottonTheme.light,
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
          reduceMotion: reduceMotion,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Widget _card(
  SyncStatus status, {
  VoidCallback? onSync,
  VoidCallback? onSignIn,
}) => SyncStatusCard(
  status: status,
  onSync: onSync ?? () {},
  onSignIn: onSignIn ?? () {},
);

final _button = find.byType(CottonButton);

void main() {
  group('states', () {
    for (final (name, icon, title, detail, action) in [
      (
        'idle',
        Icons.sync_rounded,
        'Automatic sync',
        'when possible',
        'Sync now',
      ),
      (
        'done',
        Icons.check_rounded,
        'Sync complete',
        'Uploaded: 3 · Downloaded: 2',
        'Sync now',
      ),
      (
        'unchanged',
        Icons.check_rounded,
        'Sync complete',
        'Nothing was uploaded',
        'Sync now',
      ),
      (
        'conflicts',
        Icons.sync_problem_rounded,
        'Synced with conflicts',
        '2 notes had conflicts',
        'Sync now',
      ),
      (
        'skipped',
        Icons.sync_disabled_rounded,
        'Nothing synced',
        'Another sync was already',
        'Try again',
      ),
      (
        'session',
        Icons.cloud_off_rounded,
        "Couldn't connect to sync",
        'Check your connection',
        'Try again',
      ),
      (
        'key',
        Icons.key_rounded,
        'Sign in again to sync',
        "isn't unlocked",
        'Sign in again',
      ),
      (
        'failed',
        Icons.priority_high_rounded,
        'Sync failed',
        'still on this device',
        'Try again',
      ),
    ]) {
      testWidgets(name, (tester) async {
        var syncs = 0, signIns = 0;
        await _pump(
          tester,
          _card(
            _states[name]!,
            onSync: () => syncs++,
            onSignIn: () => signIns++,
          ),
        );
        expect(find.byIcon(icon), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(find.textContaining(detail), findsOneWidget);
        expect(
          find.textContaining('Your secret key is never sent unencrypted'),
          findsOneWidget,
        );
        await tester.tap(find.text(action));
        expect((syncs, signIns), name == 'key' ? (0, 1) : (1, 0));
      });
    }

    testWidgets('running cannot be started again', (tester) async {
      var taps = 0;
      await _pump(tester, _card(const SyncRunning(), onSync: () => taps++));
      expect(find.text('Syncing…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(_button, warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('one conflict, in French', (tester) async {
      await _pump(tester, _card(const SyncDone(conflicts: 1)), locale: 'fr');
      expect(
        find.text("1 note en conflit n'a pas été envoyée."),
        findsOneWidget,
      );
      expect(find.textContaining("Rien n'a été"), findsNothing);
    });
  });

  group('layout follows the width of the card', () {
    testWidgets('narrow stacks a full-width button', (tester) async {
      await _pump(tester, _card(const SyncIdle()));
      final text = tester.getRect(find.textContaining('when possible'));
      final button = tester.getRect(_button);
      expect(button.top, greaterThan(text.bottom));
      expect(button.width, 328 - 2 * 16);
    });

    testWidgets('wide puts the button beside the text', (tester) async {
      await _pump(tester, _card(const SyncIdle()), width: 560);
      final text = tester.getRect(find.textContaining('when possible'));
      final button = tester.getRect(_button);
      expect(button.left, greaterThan(text.right));
      expect(button.width, lessThan(200));
    });

    testWidgets('large text stacks earlier', (tester) async {
      await _pump(tester, _card(const SyncIdle()), width: 560, textScale: 2);
      expect(tester.getSize(_button).width, 560 - 2 * 16);
    });

    for (final locale in ['en', 'fr']) {
      for (final width in [288.0, 328.0, 453.0, 900.0]) {
        testWidgets('nothing overflows at 200% text, $locale, $width', (
          tester,
        ) async {
          for (final status in _states.values) {
            await _pump(
              tester,
              _card(status),
              width: width,
              textScale: 2,
              locale: locale,
            );
            expect(tester.takeException(), isNull, reason: '$status');
            // The label keeps its full height inside the button.
            expect(
              tester.getSize(_button).height,
              greaterThanOrEqualTo(
                tester
                    .getSize(
                      find.descendant(of: _button, matching: find.byType(Text)),
                    )
                    .height,
              ),
            );
          }
        });
      }
    }
  });

  group('platform', () {
    for (final (platform, touch, apple) in [
      (TargetPlatform.android, true, false),
      (TargetPlatform.iOS, true, true),
      (TargetPlatform.windows, false, false),
      (TargetPlatform.linux, false, false),
      (TargetPlatform.macOS, false, true),
    ]) {
      testWidgets(platform.name, (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await _pump(tester, _card(const SyncRunning()));
          expect(tester.getSize(_button).height, touch ? 48 : 40);
          expect(
            find.byType(CottonTooltip),
            touch ? findsNothing : findsOneWidget,
          );
          expect(
            find.byType(CupertinoActivityIndicator),
            apple ? findsOneWidget : findsNothing,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('the keyboard starts a sync and keeps its place', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final sync = _Sync();
        await _pump(
          tester,
          ProviderScope(
            overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
            child: const SyncPreferences(),
          ),
        );
        Finder ring() => find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground &&
              (w.decoration as BoxDecoration).border != null,
        );
        expect(ring(), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(ring(), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(sync.calls, 1);
        expect(find.text('Syncing…'), findsOneWidget);

        sync.pending.complete(const CottonSyncResult());
        await tester.pumpAndSettle();
        expect(ring(), findsOneWidget);
        sync.pending = Completer();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(sync.calls, 2);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('accessibility', () {
    for (final (name, disable, reduce) in [
      ('removed animations', true, false),
      ('reduced motion', false, true),
    ]) {
      testWidgets('$name shows a still icon', (tester) async {
        await _pump(
          tester,
          _card(const SyncRunning()),
          disableAnimations: disable,
          reduceMotion: reduce,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
      });
    }

    testWidgets('outcomes are a live region, the initial text is not', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _card(const SyncIdle()));
      expect(
        tester.getSemantics(find.text('Automatic sync')),
        isSemantics(isLiveRegion: false),
      );
      await _pump(tester, _card(const SyncFailed()));
      final node = tester.getSemantics(find.text('Sync failed'));
      expect(node, isSemantics(isLiveRegion: true));
      expect(node.label, contains('still on this device'));
      expect(
        tester.getSemantics(find.text('Try again')),
        isSemantics(
          label: 'Try again',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    for (final dark in [false, true]) {
      testWidgets('contrast and touch targets, ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        for (final status in _states.values) {
          await _pump(tester, _card(status), dark: dark);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          if (status is SyncRunning) continue; // disabled controls are exempt
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        semantics.dispose();
      });
    }
  });

  group('SyncPreferences', () {
    late _Sync sync;

    Future<void> start(WidgetTester tester) async {
      sync = _Sync(); // here, so its future lives in the test's fake clock
      await _pump(
        tester,
        ProviderScope(
          overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
          child: const SyncPreferences(),
        ),
      );
      await tester.tap(_button);
      await tester.pump();
    }

    testWidgets('recovers from a failure without showing the raw error', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Syncing…'), findsOneWidget);
      sync.pending.complete(const CottonSyncResult(error: 'SocketException'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Sync failed'), findsOneWidget);
      expect(find.textContaining('SocketException'), findsNothing);

      sync.pending = Completer()..complete(const CottonSyncResult(pushed: 1));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Uploaded: 1 · Downloaded: 0'), findsOneWidget);
      expect(sync.calls, 2);
    });

    testWidgets('a thrown error is a failure too', (tester) async {
      await start(tester);
      sync.pending.completeError(StateError('no database'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Sync failed'), findsOneWidget);
    });

    testWidgets('signing in again asks first', (tester) async {
      // The controller looks it up when created; the fake never uses it.
      locator.registerSingleton<AuthModel>(_AuthModel());
      addTearDown(() => locator.unregister<AuthModel>());
      final auth = _Auth();
      sync = _Sync()
        ..pending.complete(
          const CottonSyncResult(
            skipped: true,
            error: 'Encryption key unavailable; sign in again to sync',
          ),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cottonSyncServiceProvider.overrideWithValue(sync),
            authStateControllerProvider.overrideWith(() => auth),
          ],
          child: MaterialApp(
            theme: CottonTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SyncPreferences()),
          ),
        ),
      );
      await tester.tap(_button);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign in again'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in again?'), findsOneWidget);
      expect(find.textContaining('notes stay on this device'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in again?'), findsNothing);
      expect(auth.logouts, 0);

      await tester.tap(find.text('Sign in again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in again').last);
      expect(auth.logouts, 1);
      expect(sync.calls, 1);
    });

    testWidgets('leaving the screen during a sync is fine', (tester) async {
      await start(tester);
      await tester.pumpWidget(const SizedBox());
      sync.pending.complete(const CottonSyncResult());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  // Against the real service: its texts are all that tells the reasons apart.
  group('SyncStatus.fromResult', () {
    final amk =
        'cotton.key.amk.b64.'
        '${const Uuid().v5(Namespace.url.value, 'cotton.account.alice')}';
    const account = {
      'cotton.backend.account': 'alice',
      'cotton.backend.localUserId': '1',
      'cotton.backend.refreshToken': 'refresh',
    };

    Future<SyncStatus> run(Map<String, String> store) async {
      final service = CottonSyncService(
        CottonApiClient(
          client: MockClient((_) async => http.Response('{}', 503)),
          baseUrl: 'http://test',
        ),
        secureStorage: _Storage({...store}),
        vault: NoteKeyVault(secureStorage: _Storage({})),
      );
      return SyncStatus.fromResult(await service.syncNow(_Database()));
    }

    Matcher skipped(SyncSkipReason reason) =>
        isA<SyncSkipped>().having((s) => s.reason, 'reason', reason);

    test('signed out', () async {
      expect(await run({}), skipped(SyncSkipReason.signedOut));
    });
    test('session not renewed', () async {
      expect(await run(account), skipped(SyncSkipReason.session));
    });
    test('account key locked', () async {
      expect(
        await run({...account, 'cotton.backend.accessToken': 'access'}),
        skipped(SyncSkipReason.key),
      );
    });
    test('server error', () async {
      expect(
        await run({
          ...account,
          'cotton.backend.accessToken': 'access',
          amk: base64Encode(List.filled(32, 7)),
        }),
        isA<SyncFailed>(),
      );
    });
    test('an unknown reason gets the general message', () {
      expect(
        SyncStatus.fromResult(
          const CottonSyncResult(skipped: true, error: 'new'),
        ),
        skipped(SyncSkipReason.unspecified),
      );
    });
  });
}
