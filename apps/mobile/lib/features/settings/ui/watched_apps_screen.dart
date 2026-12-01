import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';

class WatchedAppsScreen extends ConsumerStatefulWidget {
  const WatchedAppsScreen({super.key});

  @override
  ConsumerState<WatchedAppsScreen> createState() => _WatchedAppsScreenState();
}

class _WatchedAppsScreenState extends ConsumerState<WatchedAppsScreen> {
  List<SettingsInstalledApp> _apps = [];
  bool _loading = true;
  WatchedAppsLoadStatus? _status;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    setState(() => _loading = true);
    final result = await ref.read(settingsControllerProvider).loadWatchedApps();
    if (!mounted) return;
    setState(() {
      _apps = result.apps;
      _status = result.status;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final watched = ref.watch(watchedAppsProvider);
    final filtered = _query.isEmpty
        ? _apps
        : _apps
              .where(
                (app) =>
                    app.appName.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();

    return Scaffold(
      appBar: AppBar(title: Text(l.watchedAppsTitle)),
      body: Column(
        children: [
          if (_status == WatchedAppsLoadStatus.loaded)
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: l.watchedAppsSearchHint,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _status != WatchedAppsLoadStatus.loaded
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _status == WatchedAppsLoadStatus.unavailable
                              ? l.settingsActionUnavailable
                              : l.settingsWatchedAppsLoadFailed,
                        ),
                        if (_status == WatchedAppsLoadStatus.failed)
                          TextButton(
                            onPressed: _loadApps,
                            child: Text(l.settingsRetry),
                          ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final app = filtered[index];
                      return SwitchListTile(
                        secondary: _AppIcon(
                          packageName: app.packageName,
                          controller: ref.read(settingsControllerProvider),
                        ),
                        title: Text(app.appName),
                        value: watched.contains(app.packageName),
                        onChanged: (value) => ref
                            .read(watchedAppsProvider.notifier)
                            .setWatched(app.packageName, value),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  final String packageName;
  final SettingsController controller;

  const _AppIcon({required this.packageName, required this.controller});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: controller.loadWatchedAppIcon(packageName),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return const CircleAvatar(child: Icon(Icons.apps_rounded));
        }
        return CircleAvatar(backgroundImage: MemoryImage(bytes));
      },
    );
  }
}
