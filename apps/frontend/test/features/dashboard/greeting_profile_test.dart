import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/dashboard/presentation/widgets/greeting_profile.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _Storage implements SecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('greets by username, never by email', (tester) async {
    await locator.reset();
    addTearDown(locator.reset);
    locator
      ..registerSingleton<SecureStorage>(_Storage())
      ..registerSingleton<UserModel>(_Users())
      ..registerSingleton<ValidatorUseCase>(ValidatorUseCase());
    const account = User(
      id: 1,
      login: Login(username: 'e2e1@example.com', password: 'x'),
    );
    for (final (user, name) in [
      (account, 'e2e1'),
      // From before email sign-in.
      (
        account.copyWith(login: const Login(username: 'budi', password: 'x')),
        'budi',
      ),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(name),
          overrides: [
            currentUserControllerProvider.overrideWithBuild((_, _) => user),
            currentProfileImageProvider.overrideWithBuild(
              (_, _) => const AssetImage('assets/avatars/avatar_1.png'),
            ),
          ],
          child: MaterialApp(
            theme: CottonTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: GreetingProfile()),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining(name), findsOneWidget);
      expect(find.textContaining('@'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('@')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
