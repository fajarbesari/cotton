import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/language_model.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/profile/presentation/screens/modify_profile_screen.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/repositories/user_repository.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Users implements UserRepository {
  _Users(this.user);
  User user;
  bool fails = false;

  @override
  Future<User?> getById(int id) async => user;
  @override
  Future<User> updateUser(User updated) async {
    if (fails) throw Exception('disk full');
    return user = updated;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements CottonSyncService {
  final changed = <(int, String)>[];
  @override
  Future<void> settingChanged(int userId, String name) async =>
      changed.add((userId, name));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage implements SecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Language implements LanguageModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _Users users;
  late _Sync sync;

  Future<void> open(WidgetTester tester, String username) async {
    sync = _Sync();
    await locator.reset();
    addTearDown(locator.reset);
    // The name an account starts with is the first part of its email.
    users = _Users(
      User(
        id: 1,
        login: Login(username: username, password: 'x'),
        firstname: 'e2e1',
      ),
    );
    locator
      ..registerSingleton<UserRepository>(users)
      ..registerSingleton<SecureStorage>(_Storage())
      ..registerSingleton<LanguageModel>(_Language())
      ..registerSingleton<UserModel>(UserModel())
      ..registerSingleton<ValidatorUseCase>(ValidatorUseCase());
    final router = GoRouter(
      initialLocation: '/profile/edit',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => const Scaffold(body: Text('profile')),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (_, _) => const ModifyProfileScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cottonSyncServiceProvider.overrideWithValue(sync),
          currentUserControllerProvider.overrideWithBuild((_, _) => users.user),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: CottonTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(int i) => find.byType(TextFormField).at(i);
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
  }

  testWidgets('the email an account signs in with cannot be changed', (
    tester,
  ) async {
    await open(tester, 'e2e1@example.com');
    final email = tester.widget<EditableText>(
      find.descendant(of: field(0), matching: find.byType(EditableText)),
    );
    expect(email.controller.text, 'e2e1@example.com');
    expect(email.readOnly, isTrue);
  });

  testWidgets('the name can be saved, also with accents and digits', (
    tester,
  ) async {
    await open(tester, 'e2e1@example.com');
    await tester.enterText(field(2), 'Lefèvre');
    await tester.pump();
    await save(tester);
    expect(users.user.firstname, 'e2e1');
    expect(users.user.lastname, 'Lefèvre');
    expect(users.user.login.username, 'e2e1@example.com');
    expect(find.text('profile'), findsOneWidget);
    expect(sync.changed, [(1, 'name')], reason: 'other devices need it too');
  });

  testWidgets('a name that cannot be saved says why', (tester) async {
    await open(tester, 'e2e1@example.com');
    expect(find.textContaining('special characters'), findsNothing);
    await tester.enterText(field(1), 'Bud<>');
    await tester.pumpAndSettle();
    expect(find.textContaining('special characters'), findsOneWidget);
    await tester.enterText(field(1), 'Budi');
    await tester.pumpAndSettle();
    expect(find.textContaining('special characters'), findsNothing);
  });

  testWidgets('a failed save says so and stays on the screen', (tester) async {
    await open(tester, 'e2e1@example.com');
    users.fails = true;
    await tester.enterText(field(2), 'Lee');
    await tester.pump();
    await save(tester);
    expect(find.textContaining("Couldn't update profile"), findsOneWidget);
    expect(find.text('profile'), findsNothing);
    expect(sync.changed, isEmpty);
  });

  testWidgets('an older account without an email keeps an editable username', (
    tester,
  ) async {
    await open(tester, 'olduser');
    // Five characters is enough, as the message says.
    await tester.enterText(field(0), 'fiver');
    await tester.pump();
    await save(tester);
    expect(users.user.login.username, 'fiver');
  });
}
