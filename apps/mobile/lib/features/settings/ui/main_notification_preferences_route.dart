import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/notification_preference_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class MainNotificationPreferencesRoute extends ConsumerStatefulWidget {
  const MainNotificationPreferencesRoute({super.key});
  @override
  ConsumerState<MainNotificationPreferencesRoute> createState() =>
      _MainNotificationPreferencesRouteState();
}

class _MainNotificationPreferencesRouteState
    extends ConsumerState<MainNotificationPreferencesRoute>
    with WidgetsBindingObserver {
  NotificationPreferences? _preferences;
  bool _loading = true;
  bool _saving = false;
  NotificationPreferenceKind? _savingKind;
  (NotificationPreferenceKind, bool)? _failedWrite;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  void _refreshPermission() => ref.invalidate(permissionStatusProvider(true));

  Future<void> _load() async {
    setState(() => _loading = true);
    NotificationPreferences? value;
    try {
      value = await ref.read(notificationPreferenceControllerProvider).read();
    } catch (_) {
      // Keep the failure visible until retry.
    }
    if (!mounted) return;
    setState(() {
      _preferences = value;
      _loading = false;
    });
  }

  Future<void> _set(NotificationPreferenceKind kind, bool value) async {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        _saving ||
        _preferences == null) {
      return;
    }
    setState(() {
      _saving = true;
      _savingKind = kind;
      _failedWrite = null;
    });
    var saved = false;
    try {
      saved = await ref
          .read(notificationPreferenceControllerProvider)
          .setEnabled(kind, value);
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      if (saved) _preferences = _preferences!.withEnabled(kind, value);
      _saving = false;
      _savingKind = null;
      _failedWrite = saved ? null : (kind, value);
    });
  }

  String _permission(PermissionState state) => switch (state) {
    PermissionState.granted => approvedText(context, 'İzin verildi', 'Granted'),
    PermissionState.denied => approvedText(context, 'İzin verilmedi', 'Denied'),
    PermissionState.permanentlyDenied => approvedText(
      context,
      'Ayarlar gerekiyor',
      'Permanently denied',
    ),
    PermissionState.unknown => approvedText(context, 'Bilinmiyor', 'Unknown'),
    PermissionState.unavailable => approvedText(
      context,
      'Kullanılamıyor',
      'Unavailable',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final preferences = _preferences;
    final permission = ref.watch(permissionStatusProvider(true));
    final failedWrite = _failedWrite;
    return ApprovedPage(
      title: SettingsDestination.notifications.title(context),
      onBack: () => Navigator.of(context).pop(),
      children: [
        Text(
          approvedText(
            context,
            'Bu seçimler yalnızca bu Ana Telefondaki uyarıları kontrol eder. Aktarımı veya geçmişi durdurmaz.',
            'These choices control alerts on this Main Phone only. They do not stop forwarding or history.',
          ),
        ),
        const SizedBox(height: 16),
        if (_loading)
          Semantics(
            liveRegion: true,
            child: Text(approvedText(context, 'Yükleniyor…', 'Loading…')),
          )
        else if (preferences == null)
          RecoveryNotice(
            message: approvedText(
              context,
              'Bildirim tercihleri yüklenemedi.',
              'Couldn’t load notification preferences.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: _load,
          )
        else ...[
          for (final entry in <(NotificationPreferenceKind, String, bool)>[
            (
              NotificationPreferenceKind.calls,
              approvedText(context, 'Aramalar', 'Calls'),
              preferences.calls,
            ),
            (NotificationPreferenceKind.sms, 'SMS', preferences.sms),
            (
              NotificationPreferenceKind.mirroredApps,
              approvedText(context, 'Yansıtılan uygulamalar', 'Mirrored apps'),
              preferences.mirroredApps,
            ),
          ]) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(entry.$2),
              value: entry.$3,
              onChanged: _saving ? null : (value) => _set(entry.$1, value),
            ),
            if (_savingKind == entry.$1)
              Semantics(
                liveRegion: true,
                child: Text(approvedText(context, 'Kaydediliyor…', 'Saving…')),
              ),
            if (failedWrite != null && failedWrite.$1 == entry.$1)
              RecoveryNotice(
                message: approvedText(
                  context,
                  'Bildirim tercihi kaydedilemedi. Önceki seçim korunuyor.',
                  'Couldn’t save the notification preference. The previous choice is kept.',
                ),
                action: approvedText(context, 'Yeniden dene', 'Retry'),
                onAction: () => _set(failedWrite.$1, failedWrite.$2),
              ),
          ],
        ],
        const SizedBox(height: 24),
        Text(
          approvedText(
            context,
            'Sistem bildirim izni',
            'System notification permission',
          ),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        permission.when(
          skipLoadingOnRefresh: false,
          loading: () =>
              Text(approvedText(context, 'Kontrol ediliyor…', 'Checking…')),
          error: (_, _) => RecoveryNotice(
            message: approvedText(
              context,
              'İzin durumu kontrol edilemedi.',
              'Couldn’t check permission status.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: _refreshPermission,
          ),
          data: (states) => Text(
            _permission(
              states[PermissionKind.notifications] ?? PermissionState.unknown,
            ),
          ),
        ),
        TextButton(
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RolePermissionsRoute(isMain: true),
              ),
            );
            if (mounted) _refreshPermission();
          },
          child: Text(
            approvedText(
              context,
              'Sistem izni ayrıntıları',
              'System permission details',
            ),
          ),
        ),
      ],
    );
  }
}
