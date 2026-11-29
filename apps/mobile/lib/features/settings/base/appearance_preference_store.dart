import 'package:shared_preferences/shared_preferences.dart';

/// Uncached local storage for the appearance preference.
class AppearancePreferenceStore {
  AppearancePreferenceStore({SharedPreferencesAsync? preferences})
    : _injectedPreferences = preferences;

  static const key = 'app_appearance_mode';
  final SharedPreferencesAsync? _injectedPreferences;
  late final SharedPreferencesAsync _preferences =
      _injectedPreferences ?? SharedPreferencesAsync();

  Future<String?> read() => _preferences.getString(key);

  Future<void> write(String value) => _preferences.setString(key, value);
}
