import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_relay_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class ForegroundNotificationRelayRoute extends ConsumerStatefulWidget {
  const ForegroundNotificationRelayRoute({super.key});

  @override
  ConsumerState<ForegroundNotificationRelayRoute> createState() =>
      _ForegroundNotificationRelayRouteState();
}

class _ForegroundNotificationRelayRouteState
    extends ConsumerState<ForegroundNotificationRelayRoute>
    with WidgetsBindingObserver {
  late final ForegroundNotificationRelayController _relay;
  List<SettingsInstalledApp> _apps = const [];
  String? _selected;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  bool _foreground = true;
  int _generation = 0;
  void _withdraw() {
    _generation++;
    _relay.stop();
  }

  @override
  void initState() {
    super.initState();
    _relay = ref.read(foregroundNotificationRelayControllerProvider);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      _withdraw();
    }
    if (mounted) {
      setState(() {
        _foreground = foreground;
        if (!foreground) {
          _busy = false;
          if (_loading) {
            _loading = false;
            _failed = true;
          }
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _relay.stop(notify: false);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    // Retry any failed cleanup before a later explicit Start.
    _relay.stop();
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
      _selected = null;
    });
    try {
      await ref.read(selectedPackagesReadyProvider.future);
      final result = await ref
          .read(settingsControllerProvider)
          .loadWatchedApps();
      if (!mounted || generation != _generation) return;
      if (result.status != WatchedAppsLoadStatus.loaded) {
        throw StateError('unavailable');
      }
      final watched = ref.read(selectedPackagesProvider);
      setState(() {
        _apps = result.apps
            .where((app) => watched.contains(app.packageName))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _start() async {
    final selected = _selected;
    if (_busy ||
        !_foreground ||
        selected == null ||
        !ref.read(selectedPackagesProvider).contains(selected)) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final success = await _relay.start(selected);
    if (!mounted || generation != _generation || !_foreground) return;
    setState(() {
      _busy = false;
      _failed = !success;
    });
  }

  Future<void> _retry() async {
    if (_busy || !_foreground || !_relay.active) return;
    final generation = _generation;
    setState(() => _busy = true);
    await _relay.retry();
    if (mounted && generation == _generation) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(foregroundNotificationRelayControllerProvider);
    final watched = ref.watch(selectedPackagesProvider);
    if (consent.active && !watched.contains(consent.selectedPackage)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _withdraw();
      });
    }
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _withdraw();
      },
      child: ApprovedPage(
        title: approvedText(
          context,
          'Ön plan bildirim aktarımı prototipi',
          'Foreground notification relay prototype',
        ),
        onBack: () {
          _withdraw();
          Navigator.of(context).pop();
        },
        children: [
          Text(
            approvedText(
              context,
              'Seçtiğin tek uygulamanın bildirim başlıkları ve metinleri, yalnızca bu ekran ön plandayken karşılaştırmayla doğrulanmış Ana Telefona şifreli gönderilir. Bu kontrol yalnızca ön plan aktarım prototipini durdurur.',
              'Notification titles and text from the one app you select are sent encrypted to the compared Main Phone only while this screen is in the foreground. This control stops only the foreground relay prototype.',
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_failed)
            RecoveryNotice(
              message: approvedText(
                context,
                'Ön plan aktarımı kullanılamıyor. Seçimi ve bağlantıyı kontrol et.',
                'Foreground relay is unavailable. Check the selection and connection.',
              ),
              action: approvedText(context, 'Yeniden dene', 'Retry'),
              onAction: _busy ? null : _load,
            )
          else if (_apps.isEmpty)
            Text(
              approvedText(
                context,
                'Önce Seçili uygulamalar bölümünden bir uygulama seç.',
                'First select an app in Selected apps.',
              ),
            )
          else ...[
            Text(approvedText(context, 'Bir uygulama seç', 'Select one app')),
            for (final app in _apps)
              CheckboxListTile(
                title: Text(app.appName),
                value: _selected == app.packageName,
                onChanged: _busy || consent.active || !_foreground
                    ? null
                    : (value) => setState(
                        () =>
                            _selected = value == true ? app.packageName : null,
                      ),
              ),
          ],
          if (consent.notQueued)
            Semantics(
              liveRegion: true,
              child: RecoveryNotice(
                message: approvedText(
                  context,
                  'Bu bildirim hazırlanamadı ve yeniden denemek için kaydedilmedi. Bağlantıyı ve eşleştirmeyi kontrol edip yeni bir bildirim bekle.',
                  'This notification could not be prepared. It was not saved for retry. Check your connection and pairing, then wait for a new notification.',
                ),
              ),
            ),
          if (consent.heldUnknown)
            Semantics(
              liveRegion: true,
              child: RecoveryNotice(
                message: approvedText(
                  context,
                  'Bekleyen bildirimlerin durumu kontrol edilemedi. Aktarımı durdurmak gönderilmemiş verileri silmeyi dener.',
                  'Could not check the status of waiting notifications. Stopping the relay attempts to discard unsent data.',
                ),
              ),
            ),
          if (consent.hasHeld)
            Semantics(
              liveRegion: true,
              child: RecoveryNotice(
                message: approvedText(
                  context,
                  'Gönderim tamamlanmadı veya doğrulanamadı. Bildirim bu cihazda şifreli bekliyor; bağlantı sağlandığında bu ekran açıkken yeniden dene.',
                  'Sending has not completed or could not be confirmed. The notification is waiting encrypted on this device; retry when connected while this screen is open.',
                ),
                action: approvedText(context, 'Yeniden dene', 'Retry'),
                onAction: _busy ? null : _retry,
              ),
            ),
          if (consent.active) ...[
            Text(
              approvedText(
                context,
                'Durdurmak gönderilmemiş bildirimleri silmeyi dener. Zaten gönderilenler geri alınamaz.',
                'Stopping attempts to discard unsent notifications. Already sent items cannot be recalled.',
              ),
            ),
            FilledButton(
              onPressed: _withdraw,
              child: Text(
                approvedText(
                  context,
                  'Ön plan aktarımını durdur',
                  'Stop foreground relay',
                ),
              ),
            ),
          ] else
            FilledButton(
              onPressed:
                  _loading ||
                      _failed ||
                      _busy ||
                      !_foreground ||
                      _selected == null
                  ? null
                  : _start,
              child: Text(
                approvedText(
                  context,
                  'Ön plan aktarımını başlat',
                  'Start foreground relay',
                ),
              ),
            ),
          if (_busy)
            Semantics(
              liveRegion: true,
              label: approvedText(context, 'İşleniyor', 'Processing'),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}
