import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class RolePermissionsRoute extends ConsumerStatefulWidget {
  const RolePermissionsRoute({required this.isMain, super.key});
  final bool isMain;

  @override
  ConsumerState<RolePermissionsRoute> createState() =>
      _RolePermissionsRouteState();
}

class _RolePermissionsRouteState extends ConsumerState<RolePermissionsRoute>
    with WidgetsBindingObserver {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => ref.invalidate(permissionStatusProvider(widget.isMain));

  Future<void> _request() async {
    if (_busy || !widget.isMain) return;
    setState(() => _busy = true);
    await ref.read(permissionActionsProvider).requestNotifications();
    if (!mounted) return;
    setState(() => _busy = false);
    _refresh();
  }

  Future<void> _settings({bool notificationAccess = false}) async {
    final actions = ref.read(permissionActionsProvider);
    final opened = notificationAccess
        ? await actions.openNotificationAccessSettings()
        : await actions.openSettings();
    if (!mounted) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approvedText(
              context,
              'Ayarlar açılamadı.',
              'Could not open Settings.',
            ),
          ),
        ),
      );
    }
  }

  String _status(PermissionState state) => switch (state) {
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

  String _title(PermissionKind kind) => switch (kind) {
    PermissionKind.notifications => approvedText(
      context,
      'Uygulama bildirimleri',
      'App notifications',
    ),
    PermissionKind.calls => approvedText(context, 'Telefon', 'Phone'),
    PermissionKind.sms => 'SMS',
    PermissionKind.contacts => approvedText(context, 'Kişiler', 'Contacts'),
    PermissionKind.battery => approvedText(
      context,
      'Pil optimizasyonu muafiyeti',
      'Battery optimization exemption',
    ),
    PermissionKind.appAccess => approvedText(
      context,
      'Bildirim erişimi',
      'Notification access',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(permissionStatusProvider(widget.isMain));
    return ApprovedPage(
      title: approvedText(
        context,
        'İzinler ve gizlilik',
        'Permissions and privacy',
      ),
      onBack: () => Navigator.maybePop(context),
      children: [
        Text(
          widget.isMain
              ? approvedText(
                  context,
                  'Uygulamanın bu telefonda bildirim göstermesine izin verebilirsin. Bu izin etkinlik aktarımını başlatmaz. İzin vermeden devam edebilirsin.',
                  'Allow this app to show notifications on this phone. This permission does not start activity forwarding. You can continue without allowing it.',
                )
              : approvedText(
                  context,
                  'Bu sayfa cihaz izinlerini gösterir ve değiştirmez. İzinleri Android ayarlarında inceleyebilir veya kaldırabilirsin. İzin verilmesi, bir özelliğin etkin olduğu veya verilerin aktarıldığı anlamına gelmez.',
                  'This page shows device permissions without changing them. You can review or revoke permissions in Android settings. A granted permission does not mean a feature is active or data is being forwarded.',
                ),
        ),
        const SizedBox(height: 16),
        status.when(
          skipLoadingOnRefresh: false,
          skipLoadingOnReload: false,
          loading: () =>
              Text(approvedText(context, 'Kontrol ediliyor…', 'Checking…')),
          error: (_, _) =>
              Text(approvedText(context, 'Durum bilinmiyor', 'Status unknown')),
          data: (states) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in states.entries)
                ApprovedRow(
                  title: _title(entry.key),
                  icon: Icons.privacy_tip_outlined,
                  status: Text(_status(entry.value)),
                  action:
                      entry.key == PermissionKind.appAccess &&
                          entry.value != PermissionState.unavailable
                      ? approvedText(
                          context,
                          'Bildirim erişimini incele',
                          'Review notification access',
                        )
                      : null,
                  onAction: () => _settings(notificationAccess: true),
                ),
              if (widget.isMain &&
                  states[PermissionKind.notifications] ==
                      PermissionState.denied)
                ApprovedAction(
                  label: approvedText(
                    context,
                    'Bildirimlere izin ver',
                    'Allow notifications',
                  ),
                  busy: _busy,
                  onPressed: _request,
                ),
              if (states.values.any(
                (state) => state != PermissionState.unavailable,
              ))
                TextButton(
                  onPressed: () => _settings(),
                  child: Text(
                    approvedText(
                      context,
                      'Uygulama ayarlarını aç',
                      'Open app settings',
                    ),
                  ),
                ),
            ],
          ),
        ),
        TextButton(
          onPressed: _busy ? null : _refresh,
          child: Text(approvedText(context, 'Durumu yenile', 'Refresh status')),
        ),
        TextButton(
          onPressed: () => Navigator.maybePop(context),
          child: Text(approvedText(context, 'Şimdi değil', 'Not now')),
        ),
      ],
    );
  }
}
