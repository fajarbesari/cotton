import 'package:cotton/core/entities/email_verification.dart';
import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/presentation/screens/verify_email_screen.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _login = Login(username: 'a@example.com', password: 'password123');

class _Auth implements AuthModel {
  final created = <String>[];
  bool onDevice = false;

  @override
  Future<User?> get() async => null;
  @override
  Future<bool> existsLocally(String username) async => onDevice;
  @override
  Future<Login> checkRegistration(Login login) async => login;
  @override
  Future<User?> authentication(Login login) async =>
      User(id: 7, login: login, firstname: 'x');
  @override
  Future<User> registration(Login login) async {
    created.add(login.username);
    return User(id: 1, login: login, firstname: 'x');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements CottonSyncService {
  var codesSent = 0;
  var resendDelay = Duration.zero;
  final signedIn = <int>[];

  EmailVerification _send() => EmailVerification(
    id: 'v${++codesSent}',
    email: _login.username,
    expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    resendAt: DateTime.now().add(resendDelay),
  );

  @override
  Future<bool> registerBackend({
    required String username,
    required String password,
    required void Function(EmailVerification) onVerificationNeeded,
  }) async {
    onVerificationNeeded(_send());
    return false;
  }

  @override
  Future<bool> signInOrRegisterBackend({
    required String username,
    required String password,
    required int localUserId,
    void Function(EmailVerification)? onVerificationNeeded,
  }) async {
    onVerificationNeeded!(_send());
    return false;
  }

  @override
  Future<EmailVerification> resendRegistrationCode(
    EmailVerification verification,
  ) async => _send();

  @override
  Future<void> verifyRegistration(EmailVerification v, String code) async {
    if (code != '123456') {
      throw AuthException('Wrong code', null, 'auth.code_invalid');
    }
  }

  @override
  Future<bool> finishBackendSignIn({
    required String username,
    required String password,
    required int localUserId,
  }) async {
    signedIn.add(localUserId);
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Auth auth;
  late _Sync sync;
  late ProviderContainer container;

  setUp(() async {
    await locator.reset();
    auth = _Auth();
    sync = _Sync();
    locator.registerSingleton<AuthModel>(auth);
    container = ProviderContainer(
      overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
    );
    container.listen(authStateControllerProvider, (_, _) {});
  });
  tearDown(() async {
    container.dispose();
    await locator.reset();
  });

  AuthState state() => container.read(authStateControllerProvider);
  AuthStateController controller() =>
      container.read(authStateControllerProvider.notifier);

  test('nothing is saved on the device until the code is right', () async {
    await controller().register(_login);
    expect(state().verification?.email, _login.username);
    expect(auth.created, isEmpty);

    expect(await controller().verifyEmail('000000'), isFalse);
    expect(state().error, contains('auth.code_invalid'));
    expect(state().verification, isNotNull);
    expect(auth.created, isEmpty);

    expect(await controller().verifyEmail('123456'), isTrue);
    expect(auth.created, [_login.username]);
    expect(state().verification, isNull);
    expect(state().error, isNull);
    expect(sync.signedIn, [1]);
  });

  test('coming back with the same details needs no second email', () async {
    await controller().register(_login);
    controller().leaveVerification();
    expect(state().verification, isNull);

    await controller().register(_login);
    expect(state().verification?.id, 'v1');
    controller().leaveVerification();

    await controller().register(_login.copyWith(username: 'b@example.com'));
    expect(state().verification?.id, 'v2');
  });

  test('an account created offline is verified at sign-in', () async {
    auth.onDevice = true;
    await controller().login(_login);
    await Future<void>.delayed(Duration.zero);
    expect(state().isAuthenticated, isTrue);
    expect(state().verification, isNotNull);

    expect(await controller().verifyEmail('123456'), isTrue);
    expect(auth.created, isEmpty, reason: 'it is already on this device');
    expect(state().isAuthenticated, isTrue);
    expect(sync.signedIn, [7]);
  });

  group('screen', () {
    Future<void> open(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/register',
        routes: [
          for (final page in ['login', 'register'])
            GoRoute(
              path: '/$page',
              builder: (_, _) => Scaffold(body: Text('$page page')),
            ),
          GoRoute(
            path: '/verify',
            builder: (_, _) => const VerifyEmailScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await controller().register(_login);
      router.push('/verify').ignore();
      await tester.pumpAndSettle();
      expect(find.textContaining(_login.username), findsOneWidget);
    }

    Future<void> enter(WidgetTester tester, String code) async {
      await tester.enterText(find.byType(TextFormField), code);
      await tester.ensureVisible(find.text('Verify email'));
      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();
    }

    testWidgets('checks the code and returns to sign-in', (tester) async {
      await open(tester);
      await enter(tester, '123');
      expect(find.text('Enter the 6-digit code.'), findsOneWidget);
      await enter(tester, '000000');
      expect(find.textContaining("That code isn't right"), findsOneWidget);
      await enter(tester, '123456');
      expect(find.text('login page'), findsOneWidget);
      expect(auth.created, [_login.username]);
    });

    testWidgets('going back creates nothing and stays on the form', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('register page'), findsOneWidget);
      expect(auth.created, isEmpty);
      expect(state().verification, isNull);
    });

    testWidgets('a new code can be requested after the wait', (tester) async {
      sync.resendDelay = const Duration(minutes: 1);
      await open(tester);
      await tester.tap(find.textContaining('Send a new code in'));
      await tester.pump();
      expect(sync.codesSent, 1);
      await tester.pumpWidget(const SizedBox()); // stops the countdown

      sync.resendDelay = Duration.zero;
      await controller().resendCode();
      expect(sync.codesSent, 2);
    });
  });
}
