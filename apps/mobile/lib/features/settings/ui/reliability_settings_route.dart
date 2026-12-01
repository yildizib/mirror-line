import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class ReliabilitySettingsRoute extends ConsumerStatefulWidget {
  const ReliabilitySettingsRoute({super.key});

  @override
  ConsumerState<ReliabilitySettingsRoute> createState() =>
      _ReliabilitySettingsRouteState();
}

class _ReliabilitySettingsRouteState
    extends ConsumerState<ReliabilitySettingsRoute>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _batteryFailed = false;
  bool _batteryDenied = false;
  bool _autoStartFailed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(reliabilityStatusProvider);
    }
  }

  bool get _current => mounted && ModalRoute.of(context)?.isCurrent != false;

  Future<void> _act({
    required bool battery,
    required PermissionState state,
  }) async {
    if (!_current || _busy) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      if (battery) {
        _batteryFailed = false;
        _batteryDenied = false;
      } else {
        _autoStartFailed = false;
      }
    });
    PlatformActionResult result;
    try {
      final controller = ref.read(settingsControllerProvider);
      result = battery
          ? state == PermissionState.denied
                ? await controller.requestIgnoreBatteryOptimizations()
                : await controller.openAppInfoSettings()
          : await controller.openAutoStartSettings();
    } catch (_) {
      result = PlatformActionResult.failed;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _busy = false;
      final failed =
          result == PlatformActionResult.failed ||
          result == PlatformActionResult.unavailable;
      if (battery) {
        _batteryFailed = failed;
        _batteryDenied = result == PlatformActionResult.denied;
      } else {
        _autoStartFailed = failed;
      }
    });
    ref.invalidate(reliabilityStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(reliabilityStatusProvider);
    String text(String tr, String en) => approvedText(context, tr, en);
    return ApprovedPage(
      title: SettingsDestination.reliability.title(context),
      onBack: () {
        if (_current) Navigator.of(context).pop();
      },
      children: [
        Text(
          text(
            'Bu ayarlar yalnızca Android cihazlarda kullanılabilir. Otomatik başlatma durumu doğrulanamaz; üreticinin ayarlarını kontrol et.',
            'These settings are available only on Android. Auto-start status cannot be verified; check your device manufacturer’s settings.',
          ),
        ),
        const SizedBox(height: 16),
        if (status.isLoading)
          const ApprovedSkeleton()
        else if (status.hasError)
          RecoveryNotice(
            message: text(
              'Güvenilirlik ayarları yüklenemedi.',
              'Couldn’t load reliability settings.',
            ),
            action: text('Yeniden dene', 'Retry'),
            onAction: () => ref.invalidate(reliabilityStatusProvider),
          )
        else if (status.value case final value?) ...[
          ApprovedRow(
            title: text('Pil optimizasyonu', 'Battery optimization'),
            icon: Icons.battery_saver_outlined,
            description: text(
              'Arka planda çalışmayı desteklemek için pil optimizasyonunu gözden geçir.',
              'Review battery optimization to help the app run in the background.',
            ),
            status: Text(switch (value.battery) {
              PermissionState.granted => text(
                'Pil optimizasyonu devre dışı',
                'Battery optimization is off',
              ),
              PermissionState.denied || PermissionState.permanentlyDenied =>
                text('Pil optimizasyonu etkin', 'Battery optimization is on'),
              PermissionState.unknown => text(
                'Durum bilinmiyor',
                'Status unknown',
              ),
              PermissionState.unavailable => text(
                'Kullanılamıyor',
                'Unavailable',
              ),
            }),
            action:
                value.androidSupported &&
                    value.battery != PermissionState.unavailable &&
                    value.battery != PermissionState.granted
                ? value.battery == PermissionState.denied
                      ? text('İzin iste', 'Request permission')
                      : text('Ayarları aç', 'Open settings')
                : null,
            onAction: _busy
                ? null
                : () => _act(battery: true, state: value.battery),
          ),
          if (_batteryFailed)
            InlineMessage(
              message: text(
                'Pil ayarı açılamadı. Yeniden dene.',
                'Couldn’t open battery settings. Try again.',
              ),
            ),
          if (_batteryDenied)
            InlineMessage(
              message: text(
                'Pil optimizasyonu muafiyeti etkinleştirilmedi.',
                'Battery optimization exemption was not enabled.',
              ),
              tone: MessageTone.warning,
            ),
          ApprovedRow(
            title: text('Otomatik başlatma', 'Auto-start'),
            icon: Icons.power_settings_new,
            description: text(
              'Varsa üreticinin otomatik başlatma ayarını kontrol et. Bu uygulama durumunu doğrulayamaz.',
              'If available, check your manufacturer’s auto-start setting. This app cannot verify its status.',
            ),
            status: Text(
              !value.androidSupported
                  ? text('Kullanılamıyor', 'Unavailable')
                  : value.autoStartAvailable
                  ? text(
                      'Üretici ayarlarına yönlendirme kullanılabilir olabilir',
                      'A manufacturer settings shortcut may be available',
                    )
                  : text(
                      'Bu cihaz için ayar ekranı bilinmiyor',
                      'No known settings screen for this device',
                    ),
            ),
            action: value.androidSupported && value.autoStartAvailable
                ? text('Cihaz ayarlarını aç', 'Open device settings')
                : null,
            onAction: _busy
                ? null
                : () => _act(battery: false, state: value.battery),
          ),
          if (_autoStartFailed)
            InlineMessage(
              message: text(
                'Cihaz ayarları açılamadı. Yeniden dene.',
                'Couldn’t open device settings. Try again.',
              ),
            ),
          TextButton(
            onPressed: _busy
                ? null
                : () => ref.invalidate(reliabilityStatusProvider),
            child: Text(text('Yenile', 'Refresh')),
          ),
        ],
      ],
    );
  }
}
