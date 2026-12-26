import 'dart:convert';

import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/entities/email_verification.dart';
import 'package:cotton/core/entities/lang.dart';
import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/language_model.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/domain/models/register_model.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/form_register.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/register_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Auth implements AuthModel {
  final created = <String>[];

  @override
  Future<User?> get() async => null;

  @override
  Future<Login> checkRegistration(Login login) async => login;

  @override
  Future<User> registration(Login login) async {
    created.add(login.username);
    return User(login: login, firstname: 'x');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements CottonSyncService {
  final attempts = <String>[];
  Object? refusal;

  @override
  Future<bool> registerBackend({
    required String username,
    required String password,
    required void Function(EmailVerification) onVerificationNeeded,
  }) async {
    attempts.add(username);
    if (refusal case final r?) throw r;
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Language implements LanguageModel {
  @override
  Future<Lang> loadEnglishLang() async => Lang.fromJson(
    jsonDecode(await rootBundle.loadString('assets/lang/app_en.json'))
        as Map<String, dynamic>,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _Auth auth;
  late _Sync sync;

  setUp(() async {
    await locator.reset();
    auth = _Auth();
    sync = _Sync();
    locator.registerSingleton<AuthModel>(auth);
    locator.registerSingleton<RegisterModel>(RegisterModel());
    locator.registerLazySingleton<LanguageModel>(_Language.new);
  });
  tearDown(() => locator.reset());

  test(
    'an email the backend refuses does not become a local account',
    () async {
      sync.refusal = AuthException('taken', null, 'auth.email_taken');
      final container = ProviderContainer(
        overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
      );
      addTearDown(container.dispose);
      container.listen(authStateControllerProvider, (_, _) {});

      await container
          .read(authStateControllerProvider.notifier)
          .register(
            const Login(username: 'a@example.com', password: 'password123'),
          );

      final state = container.read(authStateControllerProvider);
      expect(state.error, contains('auth.email_taken'));
      expect(state.user, isNull);
      expect(auth.created, isEmpty);
    },
  );

  testWidgets('an invalid email shows a message and sends nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
        child: const MaterialApp(
          home: Scaffold(
            body: Form(
              child: Column(children: [FormRegister(), RegisterButton()]),
            ),
          ),
        ),
      ),
    );

    // The fields are told apart by their translated labels.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FormRegister)),
    );
    await tester.runAsync(() async {
      container.read(currentLanguageControllerProvider.notifier).initialize();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(container.read(currentLanguageControllerProvider), isNotNull);

    await tester.enterText(find.byType(TextFormField).first, 'alice@example');
    await tester.enterText(find.byType(TextFormField).last, 'password123');
    await tester.tap(find.byType(RegisterButton));
    await tester.pumpAndSettle();

    expect(find.textContaining('Enter a valid email address'), findsOneWidget);
    expect(sync.attempts, isEmpty);
  });
}
