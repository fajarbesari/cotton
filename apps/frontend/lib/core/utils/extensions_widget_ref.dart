import 'package:cotton/l10n/app_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

extension WidgetRefX on WidgetRef {
  AppLocalizations? localization(BuildContext context) =>
      AppLocalizations.of(context);
}
