import 'package:cotton/core/locator_service.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/cotton/domain/models/cipher_model.dart';
import 'package:cotton/features/cotton/presentation/screens/modify_encryptor_screen.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Cipher implements CipherModel {
  var fingerprint = 'AAAA 1111 AAAA 1111';
  Object? failure;
  final users = <int>[];

  @override
  List<String> get names => [for (final c in CipherX.ciphers) c.name];
  @override
  Future<Cipher> currentAlgorithm() async => EncryptorService.defaultAlgorithm;
  @override
  Future<String> keyFingerprint(int userId) async {
    users.add(userId);
    return fingerprint;
  }

  @override
  Future<String> generateSecretKey(int userId) async {
    if (failure case final f?) throw f;
    return fingerprint = 'BBBB 2222 BBBB 2222';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Cipher cipher;

  setUp(() async {
    await locator.reset();
    cipher = _Cipher();
    locator
      ..registerSingleton<CipherModel>(cipher)
      ..registerSingleton<AuthModel>(_Auth());
  });
  tearDown(locator.reset);

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateControllerProvider.overrideWithBuild(
            (_, _) => const AuthState(
              user: User(
                id: 4,
                login: Login(username: 'a@example.com', password: 'x'),
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ModifyEncryptorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> generate(WidgetTester tester) async {
    await tester.tap(find.text('Generate new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate new key').last);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the fingerprint of the signed-in user on request', (
    tester,
  ) async {
    await show(tester);
    expect(cipher.users, everyElement(4));
    expect(find.text('AAAA 1111 AAAA 1111'), findsNothing);
    await tester.tap(find.text('Reveal'));
    await tester.pump();
    expect(find.text('AAAA 1111 AAAA 1111'), findsOneWidget);
  });

  testWidgets('a new key shows its own fingerprint', (tester) async {
    await show(tester);
    await tester.tap(find.text('Reveal'));
    await generate(tester);
    expect(find.text('BBBB 2222 BBBB 2222'), findsOneWidget);
    expect(find.text('New encryption key generated.'), findsOneWidget);
  });

  testWidgets('a failure is not reported as success', (tester) async {
    cipher.failure = Exception('storage');
    await show(tester);
    await generate(tester);
    expect(find.text('New encryption key generated.'), findsNothing);
    expect(find.text("Couldn't generate key. Try again."), findsOneWidget);
  });
}
