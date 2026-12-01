import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/telephony/installed_apps_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

const _kWatchedPackagesKey = 'watched_packages';
const _kMigratedKey = 'watched_packages_migrated';

/// Which installed apps' notifications get mirrored to the paired device.
final watchedAppsProvider =
    StateNotifierProvider<WatchedAppsNotifier, Set<String>>((ref) {
      return WatchedAppsNotifier();
    });

class WatchedAppsNotifier extends StateNotifier<Set<String>> {
  WatchedAppsNotifier({PlatformCapabilities? capabilities})
    : _capabilities = capabilities ?? PlatformCapabilities.current(),
      super(const {}) {
    _initialLoad = _loadInitial();
  }

  final PlatformCapabilities _capabilities;
  late Future<bool> _initialLoad;
  Future<void> _pendingMutation = Future.value();

  Future<bool> _loadInitial() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getStringList(_kWatchedPackagesKey);
      if (existing != null) {
        state = existing.toSet();
        return true;
      }
      if ((prefs.getBool(_kMigratedKey) ?? false) ||
          !_capabilities.supportsAndroidFeatures) {
        state = const {};
        return true;
      }
      final List<InstalledApp> installed;
      try {
        installed = await InstalledAppsChannel.getInstalledAppsOrThrow(
          capabilities: _capabilities,
        );
      } catch (_) {
        // Keep an existing selection intact and allow a later launch to retry.
        return false;
      }
      final seeded = installed.map((app) => app.packageName).toSet();
      try {
        if (!await prefs.setStringList(_kWatchedPackagesKey, seeded.toList())) {
          await prefs.reload();
          return false;
        }
      } catch (_) {
        await prefs.reload();
        return false;
      }
      state = seeded;
      // The saved selection itself prevents repeating migration if this fails.
      try {
        await prefs.setBool(_kMigratedKey, true);
      } catch (_) {
        // The saved list is enough to avoid reseeding.
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Waits for the constructor's initial read before presenting controls.
  Future<void> load() async {
    final initial = _initialLoad;
    if (!await initial) {
      // Concurrent callers share the same retry.
      if (identical(initial, _initialLoad)) {
        _initialLoad = _loadInitial();
      }
      if (!await _initialLoad) {
        throw StateError('Unable to load selected apps');
      }
    }
  }

  bool isWatched(String packageName) => state.contains(packageName);

  /// Serializes changes and only publishes a selection once it is saved.
  Future<bool> setWatched(String packageName, bool watched) {
    final result = _pendingMutation.then((_) async {
      if (!await _initialLoad) return false;
      final updated = Set<String>.from(state);
      if (watched) {
        updated.add(packageName);
      } else {
        updated.remove(packageName);
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setStringList(
          _kWatchedPackagesKey,
          updated.toList(),
        )) {
          await prefs.reload();
          return false;
        }
        state = updated;
        return true;
      } catch (_) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
        } catch (_) {
          // Keep the last confirmed selection in memory.
        }
        return false;
      }
    });
    _pendingMutation = result.then<void>((_) {});
    return result;
  }
}
