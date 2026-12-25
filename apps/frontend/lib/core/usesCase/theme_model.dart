import '../utils/logging.dart';
import '../../services/preferences.dart';
import '../locator_service.dart';

class ThemeModel {
  final Preferences _prefs = locator<Preferences>();

  final String _themeModeKey = 'themeMode';

  late cottonThemeMode currentMode;

  // initialize thememode from secure storage
  Future<cottonThemeMode> initialize() async {
    final themeModeString = await _prefs.get(_themeModeKey);

    // if no exist, return default (system)
    if (themeModeString == null || themeModeString.isEmpty) {
      currentMode = cottonThemeMode.system;
      await _prefs.send(_themeModeKey, currentMode.name);
      return currentMode;
    }

    currentMode = cottonThemeMode.fromString(themeModeString);

    return currentMode;
  }

  // toggle theme and persist to secure storage
  Future<cottonThemeMode> toggleTheme() async {
    switch (currentMode) {
      case cottonThemeMode.light:
        currentMode = cottonThemeMode.dark;
        break;
      case cottonThemeMode.dark:
        currentMode = cottonThemeMode.system;
        break;
      case cottonThemeMode.system:
        currentMode = cottonThemeMode.light;
        break;
    }

    // store to secure storage
    await _prefs.send(_themeModeKey, currentMode.name);

    Logging.messages('stored current theme', LoggingInfo.SUCCESS);

    return currentMode;
  }
}

// an enum to be saved in the secure storage
enum cottonThemeMode {
  light,
  dark,
  system;

  const cottonThemeMode();

  static cottonThemeMode fromString(String value) {
    return cottonThemeMode.values.firstWhere(
      (theme) => theme.name == value,
      orElse: () => cottonThemeMode.system,
    );
  }
}
