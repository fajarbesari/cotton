import 'dart:ui';

import 'package:cotton/features/cotton/providers/current_localization_controller.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/os_notification_service.dart';

final osNotificationServiceProvider = Provider<OsNotificationService>((ref) {
  return OsNotificationService(
    l10n: () {
      final locale =
          ref.read(currentLocalizationControllerProvider) ??
          PlatformDispatcher.instance.locale;
      return lookupAppLocalizations(
        AppLocalizations.delegate.isSupported(locale)
            ? locale
            : const Locale('en'),
      );
    },
  );
});
