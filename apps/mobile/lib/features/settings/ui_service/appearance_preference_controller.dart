import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';

final appearancePreferenceFacadeProvider = Provider<AppearancePreferenceFacade>(
  (ref) => AppearancePreferenceFacade(),
);

final appearanceModeProvider =
    StateNotifierProvider<AppearanceModeNotifier, ThemeMode>(
      (ref) =>
          AppearanceModeNotifier(ref.watch(appearancePreferenceFacadeProvider)),
    );

class AppearanceModeNotifier extends StateNotifier<ThemeMode> {
  AppearanceModeNotifier(this._facade) : super(ThemeMode.system) {
    _load();
  }

  final AppearancePreferenceFacade _facade;
  Future<void> _writes = Future.value();
  ThemeMode _loaded = ThemeMode.system;
  bool _loadComplete = false;
  bool _hasSuccessfulWrite = false;
  int _pendingWrites = 0;

  Future<void> _load() async {
    try {
      _loaded = await _facade.read();
    } catch (_) {
      _loaded = ThemeMode.system;
    }
    _loadComplete = true;
    _publishLoaded();
  }

  void _publishLoaded() {
    if (mounted &&
        _loadComplete &&
        !_hasSuccessfulWrite &&
        _pendingWrites == 0) {
      state = _loaded;
    }
  }

  Future<bool> set(ThemeMode mode) {
    if (!mounted) return Future.value(false);
    _pendingWrites++;
    final result = _writes.then((_) async {
      var saved = false;
      try {
        if (mounted) {
          saved = await _facade.write(mode);
          if (saved) {
            _hasSuccessfulWrite = true;
            if (mounted) state = mode;
          }
        }
      } catch (_) {
        // Keep the last successfully persisted preference.
      } finally {
        _pendingWrites--;
        _publishLoaded();
      }
      return saved;
    });
    _writes = result.then((_) {});
    return result;
  }
}
