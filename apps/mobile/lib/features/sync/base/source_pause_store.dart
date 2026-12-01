import 'package:shared_preferences/shared_preferences.dart';

/// Durable local Source forwarding deadline, independent of pairing data.
class SourcePauseStore {
  SourcePauseStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const key = 'source_forwarding_pause_until';
  final SharedPreferencesAsync _preferences;

  Future<int?> read() => _preferences.getInt(key);
  Future<void> write(int? value) => value == null
      ? _preferences.remove(key)
      : _preferences.setInt(key, value);
}
