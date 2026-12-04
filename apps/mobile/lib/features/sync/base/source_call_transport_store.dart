import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores an explicit transport per account and device. Storage errors escape.
class SourceCallTransportStore {
  SourceCallTransportStore({SharedPreferencesAsync? preferences})
    : _injectedPreferences = preferences;

  final SharedPreferencesAsync? _injectedPreferences;
  late final SharedPreferencesAsync _preferences =
      _injectedPreferences ?? SharedPreferencesAsync();

  String _key(String user, String device) {
    if (user.isEmpty || device.isEmpty) throw ArgumentError('Empty scope');
    final digest = sha256.convert(utf8.encode(jsonEncode([user, device])));
    return 'source_call_transport_v1_$digest';
  }

  Future<String?> read(String user, String device) =>
      _preferences.getString(_key(user, device));

  Future<void> write(String user, String device, String value) =>
      _preferences.setString(_key(user, device), value);
}
