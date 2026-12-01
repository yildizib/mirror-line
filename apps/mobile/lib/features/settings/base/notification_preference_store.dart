import 'package:shared_preferences/shared_preferences.dart';

/// Stores all notification choices together so updates are atomic.
class NotificationPreferenceStore {
  NotificationPreferenceStore({SharedPreferencesAsync? preferences})
    : _injectedPreferences = preferences;

  static const key = 'main_notification_preferences';
  final SharedPreferencesAsync? _injectedPreferences;
  late final SharedPreferencesAsync _preferences =
      _injectedPreferences ?? SharedPreferencesAsync();

  Future<String?> read() => _preferences.getString(key);
  Future<void> write(String value) => _preferences.setString(key, value);
}
