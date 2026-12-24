import 'package:crypnote/core/controllers/current_language_controller.dart';
import 'package:crypnote/features/authentication/presentation/widgets/login/login_button.dart';

import '../../providers/auth_controller.dart';
import '../../providers/current_auth_notifier.dart';
import '../../../../core/static/spacing.dart';
import '../../../../core/utils/extensions_build_context.dart';
import '../widgets/login/form_login.dart';
import '../widgets/login/headline_login.dart';
import '../widgets/login/register_navigator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(currentLanguageControllerProvider);

    ref.listen(currentAuthProvider, (_, value) {
      if (value == AuthGuard.authenticated) {
        context.showSnackBar(lang?.authenticationsuccessful ?? '');
      }
    });

    ref.listen(authStateControllerProvider, (_, value) {
      if (value.error != null) {
        context.showSnackBar(value.error ?? lang?.registerfailed ?? 'Authentication failed');
        ref.read(authStateControllerProvider.notifier).clearError();
      }
    });

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsetsGeometry.symmetric(
            horizontal: LayoutSpacing.horizontal,
            vertical: LayoutSpacing.vertical,
          ),
          child: SingleChildScrollView(
            child: Column(
              spacing: LayoutSpacing.marginVertical,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeadlineLogin(),
                SizedBox(height: LayoutSpacing.spacer),
                FormLogin(),
                LoginButton(),
                Center(child: RegisterNavigatorButton()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
