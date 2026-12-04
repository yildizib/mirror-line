import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One versioned installation policy; scope IDs are digests, not identities.
/// Read/merge/write is serialized across instances in this Dart isolate only.
class SourceCallTransportStore {
  SourceCallTransportStore({SharedPreferencesAsync? preferences})
    : _injectedPreferences = preferences;

  static const String policyKey = 'source_call_transport_policy_v2';
  static final _digestPattern = RegExp(r'^[0-9a-f]{64}$');
  static Future<void>? _tail;
  final SharedPreferencesAsync? _injectedPreferences;
  late final SharedPreferencesAsync _preferences =
      _injectedPreferences ?? SharedPreferencesAsync();

  String _scope(String user, String device) {
    if (user.isEmpty || device.isEmpty) throw ArgumentError('Empty scope');
    return sha256.convert(utf8.encode(jsonEncode([user, device]))).toString();
  }

  Future<T> _serialized<T>(Future<T> Function() operation) async {
    final previous = _tail;
    final completed = Completer<void>();
    final tail = completed.future;
    _tail = tail;
    try {
      if (previous != null) await previous;
      return await operation();
    } finally {
      completed.complete();
      if (identical(_tail, tail)) _tail = null;
    }
  }

  Future<Map<String, String>> _readPolicy() async {
    final raw = await _preferences.getString(policyKey);
    if (raw == null) return {};
    if (raw.length > 65536) throw StateError('Call policy invalid');
    final Object? value;
    try {
      value = jsonDecode(raw);
    } catch (_) {
      throw StateError('Call policy invalid');
    }
    if (value is! Map<String, dynamic> ||
        value.length != 2 ||
        value['version'] is! int ||
        value['version'] != 2 ||
        value['choices'] is! Map<String, dynamic> ||
        jsonEncode(value) != raw) {
      throw StateError('Call policy invalid');
    }
    final choices = value['choices'] as Map<String, dynamic>;
    if (choices.length > 512 ||
        choices.entries.any(
          (entry) =>
              !_digestPattern.hasMatch(entry.key) ||
              (entry.value != 'legacy' && entry.value != 'server'),
        )) {
      throw StateError('Call policy invalid');
    }
    return choices.map((key, value) => MapEntry(key, value as String));
  }

  Future<String?> read(String user, String device) => _serialized(() async {
    return (await _readPolicy())[_scope(user, device)];
  });

  /// For an ownerless legacy install, any configured server scope blocks LAN.
  Future<bool> hasServerChoice() => _serialized(() async {
    return (await _readPolicy()).values.contains('server');
  });

  Future<void> write(String user, String device, String value) =>
      _serialized(() async {
        if (value != 'legacy' && value != 'server') {
          throw ArgumentError('Invalid call transport');
        }
        final choices = await _readPolicy();
        choices[_scope(user, device)] = value;
        if (choices.length > 512) throw StateError('Call policy full');
        final sorted = Map.fromEntries(
          choices.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
        );
        await _preferences.setString(
          policyKey,
          jsonEncode({'version': 2, 'choices': sorted}),
        );
      });
}
