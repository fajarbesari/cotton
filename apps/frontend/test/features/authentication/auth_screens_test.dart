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
import 'package:cotton/features/authentication/presentation/screens/login_screen.dart';
import 'package:cotton/features/authentication/presentation/screens/register_screen.dart';
import 'package:cotton/features/authentication/presentation/screens/verify_email_screen.dart';
import 'package:cotton/features/authentication/presentation/widgets/login/login_button.dart';
import 'package:cotton/features/authentication/presentation/widgets/register/register_button.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Auth implements AuthModel {
  final logins = <String>[];
  Object? refusal;

  @override
  Future<User?> get() async => null;
  @override
  Future<bool> existsLocally(String username) async => true;
  @override
  Future<User?> authentication(Login login) async {
    logins.add(login.username);
    if (refusal case final r?) throw r;
    return User(login: login, firstname: 'x');
  }

  @override
  Future<Login> checkRegistration(Login login) async => login;
  @override
  Future<User> registration(Login login) async =>
      User(login: login, firstname: 'x');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements CottonSyncService {
  Object? refusal;
  var asksForCode = true;

  @override
  Future<bool> registerBackend({
    required String username,
    required String password,
    required void Function(EmailVerification) onVerificationNeeded,
  }) async {
    if (refusal case final r?) throw r;
    if (asksForCode) {
      final now = DateTime.now();
      onVerificationNeeded(
        EmailVerification(
          id: 'v',
          email: username,
          expiresAt: now.add(const Duration(minutes: 15)),
          resendAt: now,
        ),
      );
    }
    return false;
  }

  @override
  Future<void> verifyRegistration(EmailVerification v, String code) async {}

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

  Future<void> open(
    WidgetTester tester, {
    String page = '/login',
    Locale locale = const Locale('en'),
    Size size = const Size(360, 740),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: page,
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
        GoRoute(path: '/verify', builder: (_, _) => const VerifyEmailScreen()),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
    );
    addTearDown(container.dispose);
    // As in main.dart.
    container.listen(authStateControllerProvider, (previous, next) {
      if (previous?.verification == null && next.verification != null) {
        router.push('/verify').ignore();
      }
    });
    // The fields are told apart by their translated labels.
    container.listen(currentLanguageControllerProvider, (_, _) {});
    await tester.runAsync(() async {
      container.read(currentLanguageControllerProvider.notifier).initialize();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(container.read(currentLanguageControllerProvider), isNotNull);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: CottonTheme.light,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.byType(TextFormField).first, email);
    await tester.enterText(find.byType(TextFormField).last, password);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  EditableText field(WidgetTester tester, int index) => tester
      .widgetList<EditableText>(find.byType(EditableText))
      .elementAt(index);

  Finder username() => find.textContaining(
    RegExp("user ?name|nom d'utilisateur", caseSensitive: false),
  );

  for (final page in ['/login', '/register']) {
    for (final (locale, label) in [('en', 'Email'), ('fr', 'E-mail')]) {
      testWidgets('$page asks for an email in $locale', (tester) async {
        await open(tester, page: page, locale: Locale(locale));

        expect(find.text(label), findsOneWidget);
        expect(find.byIcon(Icons.mail_outline_rounded), findsOneWidget);
        expect(field(tester, 0).keyboardType, TextInputType.emailAddress);
        expect(field(tester, 0).autofillHints, contains(AutofillHints.email));
        expect(username(), findsNothing);
        expect(find.textContaining('local'), findsNothing);
        expect(find.textContaining(RegExp(r'\w\?\w')), findsNothing);

        // Leaving everything empty points at the fields.
        await tap(
          tester,
          find.byType(page == '/login' ? LoginButton : RegisterButton),
        );
        expect(username(), findsNothing);
        expect(auth.logins, isEmpty);
      });
    }

    testWidgets('$page fits a narrow screen with large text', (tester) async {
      await open(
        tester,
        page: page,
        locale: const Locale('fr'),
        size: const Size(320, 640),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the fields have their label as accessible name', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, page: '/register');
    for (final (i, label) in ['Email', 'Password'].indexed) {
      expect(
        tester.getSemantics(find.byType(EditableText).at(i)).label,
        startsWith(label),
      );
    }
    semantics.dispose();
  });

  group('sign-in', () {
    testWidgets('an older account signs in with a plain username', (
      tester,
    ) async {
      await open(tester);
      await fill(tester, 'alice', 'password123');
      await tap(tester, find.byType(LoginButton));
      expect(auth.logins, ['alice']);
      expect(find.byType(CottonInlineAlert), findsNothing);
    });

    testWidgets('the keyboard action signs in', (tester) async {
      await open(tester);
      await fill(tester, 'a@example.com', 'password123');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(auth.logins, ['a@example.com']);
    });

    testWidgets('empty fields each show what is missing', (tester) async {
      await open(tester);
      await tap(tester, find.byType(LoginButton));
      expect(find.text("Email can't be empty."), findsOneWidget);
      expect(find.text("Password can't be empty."), findsOneWidget);
      expect(find.byType(CottonInlineAlert), findsNothing);
    });

    for (final (code, message) in [
      ('invalid_credentials', 'Email or password is incorrect'),
      ('backend_unreachable', "Can't reach the server"),
      ('backend_failed', "The server couldn't sign you in"),
      ('account_disabled', 'This account has been disabled'),
      ('session_persist_failed', "couldn't save your session"),
      ('something_new', 'Something went wrong'),
    ]) {
      testWidgets('auth.$code has its own message', (tester) async {
        // The text must not matter, only the code.
        auth.refusal = AuthException('invalid password', null, 'auth.$code');
        await open(tester);
        await fill(tester, 'a@example.com', 'password123');
        await tap(tester, find.byType(LoginButton));
        expect(find.text("Couldn't sign in"), findsOneWidget);
        expect(find.textContaining(message), findsOneWidget);
        expect(username(), findsNothing);
      });
    }
  });

  group('registration', () {
    testWidgets('leads through the code back to sign-in', (tester) async {
      await open(tester);
      await fill(tester, 'a@example.com', 'wrong-password');
      await tap(tester, find.textContaining('Sign up'));
      expect(find.textContaining('email you a 6-digit code'), findsOneWidget);
      expect(field(tester, 0).controller.text, 'a@example.com');
      expect(field(tester, 1).controller.text, isEmpty);

      await fill(tester, 'a@example.com', 'password123');
      await tap(tester, find.byType(RegisterButton));
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.textContaining('a@example.com'), findsOneWidget);

      await tap(tester, find.textContaining('Change your email'));
      expect(find.text('Create your account'), findsOneWidget);
      await tap(tester, find.byType(RegisterButton));

      await tester.enterText(find.byType(TextFormField), '123456');
      await tap(tester, find.text('Verify email'));
      expect(find.text('Your account is ready'), findsOneWidget);
      expect(find.byType(LoginButton), findsOneWidget);
    });

    testWidgets('without a code also ends at sign-in', (tester) async {
      sync.asksForCode = false;
      await open(tester, page: '/register');
      await fill(tester, 'a@example.com', 'password123');
      await tap(tester, find.byType(RegisterButton));
      expect(find.text('Your account is ready'), findsOneWidget);
    });

    testWidgets('its error does not follow to sign-in', (tester) async {
      sync.refusal = AuthException('taken', null, 'auth.email_taken');
      await open(tester);
      await tap(tester, find.textContaining('Sign up'));
      await fill(tester, 'a@example.com', 'password123');
      await tap(tester, find.byType(RegisterButton));
      expect(find.text('Account not created'), findsOneWidget);
      expect(find.textContaining('already registered'), findsOneWidget);

      await tap(tester, find.textContaining('Already have an account?'));
      expect(find.byType(LoginButton), findsOneWidget);
      expect(find.byType(CottonInlineAlert), findsNothing);
    });

    testWidgets('opened by its address, it still leads to sign-in', (
      tester,
    ) async {
      await open(tester, page: '/register');
      await tap(tester, find.byType(BackButton));
      expect(find.byType(LoginButton), findsOneWidget);
    });
  });
}
