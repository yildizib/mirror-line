import 'package:flutter/material.dart';
import 'package:mirrorline/features/settings/base/appearance_preference_store.dart';

class AppearancePreferenceFacade {
  AppearancePreferenceFacade({AppearancePreferenceStore? store})
    : _store = store ?? AppearancePreferenceStore();

  final AppearancePreferenceStore _store;

  Future<ThemeMode> read() async {
    try {
      return switch (await _store.read()) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      return ThemeMode.system;
    }
  }

  Future<bool> write(ThemeMode mode) async {
    try {
      await _store.write(mode.name);
      return true;
    } catch (_) {
      return false;
    }
  }
}
