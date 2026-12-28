import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/l10n/app_localization.dart';

extension ImportanceLabel on ImportanceLevel {
  /// The name shown for this priority wherever it appears.
  String label(AppLocalizations? l10n) => switch (this) {
    ImportanceLevel.levelOne => l10n?.priorityLow ?? 'Low',
    ImportanceLevel.levelTwo => l10n?.priorityNormal ?? 'Normal',
    ImportanceLevel.levelThree => l10n?.priorityHigh ?? 'High',
    ImportanceLevel.levelFour => l10n?.priorityCritical ?? 'Critical',
  };
}
