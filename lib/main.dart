import 'package:crypnote/core/controllers/current_language_controller.dart';
import 'package:crypnote/core/router/router_provider.dart';
import 'package:crypnote/features/crypnote/providers/current_localization_controller.dart';
import 'package:crypnote/features/crypnote/providers/os_notification_service_provider.dart';
import 'package:crypnote/l10n/app_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_localizations/flutter_localizations.dart' as fl;
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'features/profile/providers/current_theme_controller.dart';
import 'core/locator_service.dart';
import 'core/utils/crypnote_theme.dart';
import 'core/usesCase/theme_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  CurrentLocalizationController.initializeFormattedDateTime();

  // initialize singleton service
  // implement one service for all
  await initializeServices();

  await locator.allReady();

  runApp(
    ProviderScope(
      observers: [
        // AppProviderObserver()
      ],
      child: CrypnoteApp(),
    ),
  );
}

class CrypnoteApp extends ConsumerWidget {
  const CrypnoteApp({super.key});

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
      Future.microtask(
        () => ref.read(currentLanguageControllerProvider.notifier).initialize(),
      );
      FlutterNativeSplash.remove();
      return null;
    }, const []);

    return child;
  }
}

class _MainApp extends HookConsumerWidget {
  // ignore: unused_element_parameter
  const _MainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    CrypnoteTheme theme = CrypnoteTheme();

    Brightness brightness = PlatformDispatcher.instance.platformBrightness;

    final themeMode = ref.watch(currentThemeControllerProvider);

    final route = ref.watch(routerProvider);

    useEffect(() {
      final os = ref.read(osNotificationServiceProvider);
      os.setRouteHandler((r) {
        route.go(r);
      });
      Future.microtask(() async {
        final initial = await os.getInitialRoute();
        if (initial != null && initial.isNotEmpty) {
          route.go(initial);
        }
      });
      return null;
    }, const []);

    return MaterialApp.router(
      routerConfig: route,
      theme:
          brightness == Brightness.light && themeMode == CrypnoteThemeMode.light
          ? theme.light()
          : theme.dark(),
      darkTheme: theme.dark(),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        fl.GlobalMaterialLocalizations.delegate,
        fl.GlobalWidgetsLocalizations.delegate,
        fl.GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
    );
  }
}
