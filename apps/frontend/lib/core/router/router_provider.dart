import 'package:cotton/features/cotton/presentation/screens/elapsed_encryptbox.dart';
import 'package:cotton/features/cotton/presentation/screens/recycle_collection_screen.dart';

import '../../features/authentication/providers/auth_controller.dart';
import '../../features/authentication/providers/current_auth_notifier.dart';
import '../../features/cotton/presentation/screens/create_pin_dialog.dart';
import '../../features/cotton/presentation/screens/decryption_screen.dart';
import '../../features/authentication/presentation/screens/login_screen.dart';
import '../../features/cotton/presentation/widgets/encryptbox_collection/pin_dialog.dart';
import '../../features/authentication/presentation/screens/register_screen.dart';
import '../../features/authentication/presentation/screens/verify_email_screen.dart';
import '../../widgets/scaffold_with_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'router_provider.g.dart';

@riverpod
GoRouter router(Ref ref) {
  final refreshable = ValueNotifier<AuthGuard>(AuthGuard.unknown);

  ref
    ..onDispose(refreshable.dispose)
    ..listen(currentAuthProvider, (_, value) {
      refreshable.value = value;
    });

  final GoRouter router = GoRouter(
    debugLogDiagnostics: true,
    routes: [
      GoRoute(path: '/', builder: (context, state) => Scaffold()),
      GoRoute(path: '/login', builder: (context, state) => LoginScreen()),
      GoRoute(path: '/register', builder: (context, state) => RegisterScreen()),
      GoRoute(
        path: '/verifyEmail',
        // Nothing to verify, for example after reloading the page.
        redirect: (_, _) =>
            ref.read(authStateControllerProvider).verification == null
            ? '/'
            : null,
        builder: (context, state) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: '/createPin',
        builder: (context, state) => CreatePinScreen(),
      ),
      GoRoute(
        path: '/validatePin',
        builder: (context, state) => PinDialogDecryption(),
      ),
      GoRoute(
        path: '/decryption',
        builder: (context, state) => DecryptionScreen(),
      ),
      GoRoute(
        path: '/encryption/recycle',
        builder: (context, state) => RecycleCollectionScreen(),
      ),
      GoRoute(
        path: '/elapsedEncryptBox',
        builder: (context, state) => ElapsedcottonScreen(),
      ),

      StatefulShellRoute.indexedStack(
        builder: (_, _, s) =>
            ScaffoldWithNavigation(statefulNavigationShell: s),
        branches: [
          for (final nav in navbar)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: nav.path,
                  builder: (_, _) => nav.child,
                  routes: [
                    if (nav.routes != null) ...[
                      for (final nesnav in nav.routes!)
                        GoRoute(path: nesnav.path, builder: nesnav.builder),
                    ],
                  ],
                ),
              ],
            ),
        ],
      ),
    ],

    redirect: (_, state) {
      print(refreshable.value);
      if (!refreshable.value.allowedPath.contains(state.fullPath)) {
        return refreshable.value.redirectPath;
      }

      return null;
    },
    refreshListenable: refreshable,
    errorBuilder: (_, _) => SizedBox(),
  );

  return router;
}
