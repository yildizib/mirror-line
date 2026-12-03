import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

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
  final _search = TextEditingController();
  final Set<String> _busy = {};
  final Map<String, bool> _failed = {};
  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadApps() async {
    if (!_loading) setState(() => _loading = true);
    try {
      final result = await ref
          .read(settingsControllerProvider)
          .loadWatchedApps();
      if (!mounted) return;
      setState(() {
        if (result.status == WatchedAppsLoadStatus.loaded) _apps = result.apps;
        _status = result.status;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _status = WatchedAppsLoadStatus.failed;
        _loading = false;
      });
    }
  }

  Future<void> _setSelected(String packageName, bool selected) async {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        _busy.contains(packageName)) {
      return;
    }
    setState(() {
      _busy.add(packageName);
      _failed.remove(packageName);
    });
    var saved = false;
    try {
      saved = await ref
          .read(settingsControllerProvider)
          .setPackageSelected(packageName, selected);
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      _busy.remove(packageName);
      if (!saved) {
        _failed[packageName] = selected;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final watched = ref.watch(selectedPackagesProvider);
    final readiness = ref.watch(selectedPackagesReadyProvider);
    final filtered = _apps.where((app) {
      final query = _query.trim().toLowerCase();
      return app.appName.toLowerCase().contains(query) ||
          app.packageName.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l.watchedAppsTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              approvedText(
                context,
                'Uygulama seçimleri yansıtma için bu telefona kaydedilir. Ayrı ön plan aktarımı prototipinde bir uygulama seçip Başlat’a basman gerekir.',
                'App choices are saved on this phone for mirroring. The separate foreground relay prototype requires choosing one app and pressing Start.',
              ),
            ),
          ),
          if (!_loading && _status == WatchedAppsLoadStatus.loaded)
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  labelText: l.watchedAppsSearchHint,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
          if (!_loading &&
              _status == WatchedAppsLoadStatus.loaded &&
              readiness.hasError)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: InlineMessage(
                      message: approvedText(
                        context,
                        'Kaydedilen seçim yüklenemedi.',
                        'Could not load saved selection.',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(selectedPackagesReadyProvider),
                    child: Text(l.settingsRetry),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: approvedText(
                        context,
                        'Yükleniyor…',
                        'Loading…',
                      ),
                    ),
                  )
                : _status != WatchedAppsLoadStatus.loaded
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: InlineMessage(
                            message:
                                _status == WatchedAppsLoadStatus.unavailable
                                ? l.settingsActionUnavailable
                                : l.settingsWatchedAppsLoadFailed,
                          ),
                        ),
                        if (_status == WatchedAppsLoadStatus.failed)
                          TextButton(
                            onPressed: _loadApps,
                            child: Text(l.settingsRetry),
                          ),
                      ],
                    ),
                  )
                : filtered.isEmpty
                ? Center(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _apps.isEmpty
                                ? approvedText(
                                    context,
                                    'Yüklü uygulama bulunamadı.',
                                    'No installed apps found.',
                                  )
                                : approvedText(
                                    context,
                                    'Aramanızla eşleşen uygulama yok.',
                                    'No apps match your search.',
                                  ),
                          ),
                          if (_apps.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              child: Text(
                                approvedText(
                                  context,
                                  'Aramayı temizle',
                                  'Clear search',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final app = filtered[index];
                      final busy = _busy.contains(app.packageName);
                      final failedValue = _failed[app.packageName];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            secondary: _AppIcon(
                              packageName: app.packageName,
                              controller: ref.read(settingsControllerProvider),
                            ),
                            title: Text(app.appName),
                            value: watched.contains(app.packageName),
                            onChanged:
                                busy ||
                                    readiness.isLoading ||
                                    readiness.hasError
                                ? null
                                : (value) =>
                                      _setSelected(app.packageName, value),
                          ),
                          if (busy)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: LinearProgressIndicator(
                                semanticsLabel: approvedText(
                                  context,
                                  'Kaydediliyor…',
                                  'Saving…',
                                ),
                              ),
                            ),
                          if (failedValue != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InlineMessage(
                                      message: approvedText(
                                        context,
                                        'Seçim kaydedilemedi.',
                                        'Could not save selection.',
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed:
                                        readiness.isLoading ||
                                            readiness.hasError
                                        ? null
                                        : () => _setSelected(
                                            app.packageName,
                                            failedValue,
                                          ),
                                    child: Text(l.settingsRetry),
                                  ),
                                ],
                              ),
                            ),
                        ],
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
