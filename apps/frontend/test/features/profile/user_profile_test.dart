import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/profile/presentation/widgets/username_profile.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Users implements UserModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Validator implements ValidatorUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<List<String?>> texts(WidgetTester tester, String signIn) async {
    await locator.reset();
    addTearDown(locator.reset);
    locator
      ..registerSingleton<UserModel>(_Users())
      ..registerSingleton<ValidatorUseCase>(_Validator());
    final user = User(
      id: 1,
      login: Login(username: signIn, password: 'x'),
      firstname: 'Zoë',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserControllerProvider.overrideWithBuild((_, _) => user),
        ],
        child: MaterialApp(
          theme: CottonTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: UserProfile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return [
      for (final text in tester.widgetList<Text>(find.byType(Text))) text.data,
    ];
  }

  testWidgets('shows the username and the email', (tester) async {
    expect(await texts(tester, 'e2e1@example.com'), [
      'Account',
      'Username',
      'e2e1',
      'Email',
      'e2e1@example.com',
    ]);
  });

  testWidgets('an account without an email has only a username', (tester) async {
    expect(await texts(tester, 'olduser'), ['Account', 'Username', 'olduser']);
  });
}
