import 'package:shared_preferences/shared_preferences.dart';

/// Local storage for the app's locale override.
class LocalePreferenceStore {
  static const key = 'app_locale';

  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<bool> write(String? tag) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final saved = await (tag == null
          ? prefs.remove(key)
          : prefs.setString(key, tag));
      if (saved) return true;
    } catch (_) {
      // SharedPreferences updates its cache before the platform write.
    }
    try {
      await prefs.reload();
    } catch (_) {
      // Recovery is best effort; the platform may also reject reads.
    }
    return false;
  }
}
