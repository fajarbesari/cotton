import 'dart:async';
import 'package:cotton/core/controllers/current_language_controller.dart';
import 'package:cotton/core/router/router_provider.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/cotton/providers/current_localization_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/providers/refresh_after_pull.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_localizations/flutter_localizations.dart' as fl;
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'features/profile/providers/current_theme_controller.dart';
import 'core/locator_service.dart';
import 'core/usesCase/theme_model.dart';
import 'package:cotton_ui/cotton_ui.dart' as cotton_ui;
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  CurrentLocalizationController.initializeFormattedDateTime();

  // initialize singleton service
  // implement one service for all
  await initializeServices();

  await locator.allReady();

  // Preload theme to avoid a light/dark flash on startup.
  await locator<ThemeModel>().initialize();

  runApp(
    ProviderScope(
      observers: [
        // AppProviderObserver()
      ],
      child: CottonApp(),
    ),
  );
}

class CottonApp extends ConsumerWidget {
  const CottonApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _EigerInitialization(child: _MainApp());
  }
}

class _EigerInitialization extends HookConsumerWidget {
  const _EigerInitialization({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      unawaited(Future.microtask(
        () => ref.read(currentLanguageControllerProvider.notifier).initialize(),
      ));
      return null;
    }, const []);

    // Until it is known whether someone is signed in, the router shows the
    // sign-in screen. Keep the splash over it.
    final authKnown = ref.watch(
      authStateControllerProvider.select(
        (s) => s.isAuthenticated != null || s.error != null,
      ),
    );
    useEffect(() {
      if (authKnown) FlutterNativeSplash.remove();
      return null;
    }, [authKnown]);

    return child;
  }
}

class _MainApp extends HookConsumerWidget {
  // ignore: unused_element_parameter
  const _MainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(currentThemeControllerProvider);
    final locale = ref.watch(currentLocalizationControllerProvider);

    final route = ref.watch(routerProvider);
    ref.watch(refreshAfterPullProvider);

    // Registering asks for the emailed code, and so does signing in to an
    // account that was created offline.
    ref.listen(authStateControllerProvider.select((s) => s.verification), (
      previous,
      next,
    ) {
      if (previous == null && next != null) unawaited(route.push('/verifyEmail'));
    });

    useEffect(() {
      final os = ref.read(osNotificationServiceProvider);
      os.setRouteHandler((r) {
        route.go(r);
      });
      unawaited(Future.microtask(() async {
        final initial = await os.getInitialRoute();
        if (initial != null && initial.isNotEmpty) {
          route.go(initial);
        }
      }));
      return null;
    }, const []);

    final materialThemeMode = switch (themeMode) {
      CottonThemeMode.light => ThemeMode.light,
      CottonThemeMode.dark => ThemeMode.dark,
      CottonThemeMode.system => ThemeMode.system,
    };

    return MaterialApp.router(
      routerConfig: route,
      theme: cotton_ui.CottonTheme.light,
      darkTheme: cotton_ui.CottonTheme.dark,
      themeMode: materialThemeMode,
      locale: locale,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        GlobalMaterialLocalizations.delegate,
        fl.GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        // Dates are formatted without a context, so tell intl the language.
        Intl.defaultLocale = Localizations.localeOf(context).toLanguageTag();
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
