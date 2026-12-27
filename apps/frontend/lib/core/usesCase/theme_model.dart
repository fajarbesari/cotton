import '../utils/logging.dart';
import '../../services/preferences.dart';
import '../locator_service.dart';

class ThemeModel {
  final Preferences _prefs = locator<Preferences>();

  final String _themeModeKey = 'themeMode';

  late CottonThemeMode currentMode;

  // initialize thememode from secure storage
  Future<CottonThemeMode> initialize() async {
    final themeModeString = await _prefs.get(_themeModeKey);

    // if no exist, return default (system)
    if (themeModeString == null || themeModeString.isEmpty) {
      currentMode = CottonThemeMode.system;
      await _prefs.send(_themeModeKey, currentMode.name);
      return currentMode;
    }

    currentMode = CottonThemeMode.fromString(themeModeString);

    return currentMode;
  }

  // toggle theme and persist to secure storage
  Future<CottonThemeMode> toggleTheme() async {
    switch (currentMode) {
      case CottonThemeMode.light:
        currentMode = CottonThemeMode.dark;
        break;
      case CottonThemeMode.dark:
        currentMode = CottonThemeMode.system;
        break;
      case CottonThemeMode.system:
        currentMode = CottonThemeMode.light;
        break;
    }

    // store to secure storage
    await _prefs.send(_themeModeKey, currentMode.name);

    Logging.messages('stored current theme', LoggingInfo.success);

    return currentMode;
  }
}

// an enum to be saved in the secure storage
enum CottonThemeMode {
  light,
  dark,
  system;

  const CottonThemeMode();

  static CottonThemeMode fromString(String value) {
    return CottonThemeMode.values.firstWhere(
      (theme) => theme.name == value,
      orElse: () => CottonThemeMode.system,
    );
  }
}
