import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mirrorline/features/permissions/ui_service/source_purpose_consent_controller.dart';
import 'package:mirrorline/features/permissions/ui_service/source_sms_transport_controller.dart';
import 'package:mirrorline/features/permissions/ui_service/source_call_transport_controller.dart';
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
  SourceConsentPurpose? _unavailable;
  PermissionKind? _failedAction;
  bool _settingsFailed = false;
  bool _transportWriteFailed = false;
  bool _callTransportWriteFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.isMain) {
      unawaited(ref.read(sourcePurposeConsentControllerProvider).refresh());
    }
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

  void _refresh({bool clearErrors = true}) {
    if (clearErrors &&
        (_failedAction != null ||
            _settingsFailed ||
            _transportWriteFailed ||
            _callTransportWriteFailed)) {
      setState(() {
        _failedAction = null;
        _settingsFailed = false;
        _transportWriteFailed = false;
        _callTransportWriteFailed = false;
      });
    }
    ref.invalidate(permissionStatusProvider(widget.isMain));
    if (!widget.isMain) {
      unawaited(ref.read(sourcePurposeConsentControllerProvider).refresh());
      ref.invalidate(sourceSmsTransportControllerProvider);
      ref.invalidate(sourceCallTransportControllerProvider);
    }
  }

  Future<void> _request() async {
    if (_busy || !widget.isMain) return;
    setState(() => _busy = true);
    await ref.read(permissionActionsProvider).requestNotifications();
    if (!mounted) return;
    setState(() => _busy = false);
    _refresh();
  }

  Future<void> _requestSource(PermissionKind kind) async {
    if (_busy || widget.isMain) return;
    setState(() {
      _busy = true;
      _failedAction = null;
    });
    final result = await ref
        .read(permissionActionsProvider)
        .requestSource(kind);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failedAction = result.failed ? kind : null;
    });
    _refresh(clearErrors: false);
  }

  Future<void> _settings({
    bool notificationAccess = false,
    PermissionKind? kind,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failedAction = null;
      _settingsFailed = false;
    });
    final actions = ref.read(permissionActionsProvider);
    final opened = notificationAccess
        ? await actions.openNotificationAccessSettings()
        : await actions.openSettings();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!opened && !widget.isMain) {
        _failedAction = kind;
        _settingsFailed = kind == null;
      }
    });
    if (!opened && widget.isMain) {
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

  String? _action(PermissionKind kind, PermissionState state) {
    if (kind == PermissionKind.appAccess) {
      if (state == PermissionState.unknown ||
          state == PermissionState.unavailable) {
        return null;
      }
      return approvedText(
        context,
        'Bildirim erişimini incele',
        'Review notification access',
      );
    }
    if (widget.isMain ||
        kind == PermissionKind.battery ||
        state == PermissionState.granted ||
        state == PermissionState.unknown ||
        state == PermissionState.unavailable) {
      return null;
    }
    if (state == PermissionState.permanentlyDenied) {
      return approvedText(
        context,
        'Ayarları aç: ${_title(kind)}',
        'Open settings: ${_title(kind)}',
      );
    }
    if (state == PermissionState.denied) {
      return approvedText(
        context,
        'İzin iste: ${_title(kind)}',
        'Request permission: ${_title(kind)}',
      );
    }
    return null;
  }

  void _act(PermissionKind kind, PermissionState state) {
    if (kind == PermissionKind.appAccess) {
      _settings(notificationAccess: true, kind: kind);
    } else if (state == PermissionState.permanentlyDenied ||
        state == PermissionState.denied) {
      _requestSource(kind);
    }
  }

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
                  'İzinleri ayrı ayrı inceleyebilir ve isteyebilirsin. İzin verilmesi, bir özelliğin etkin olduğu veya verilerin aktarıldığı anlamına gelmez.',
                  'Review and request permissions individually. A granted permission does not mean a feature is active or data is being forwarded.',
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
              for (final entry in states.entries) ...[
                ApprovedRow(
                  title: _title(entry.key),
                  icon: Icons.privacy_tip_outlined,
                  status: Text(_status(entry.value)),
                  action: _action(entry.key, entry.value),
                  onAction: _busy ? null : () => _act(entry.key, entry.value),
                ),
                if (_failedAction == entry.key)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      approvedText(
                        context,
                        'İşlem tamamlanamadı. Yeniden dene.',
                        'Could not complete this action. Try again.',
                      ),
                    ),
                  ),
              ],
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
                  onPressed: _busy ? null : () => _settings(),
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
        if (!widget.isMain) ...[
          const SizedBox(height: 16),
          Text(approvedText(context, 'Aktarım onayları', 'Forwarding consent')),
          Text(
            approvedText(
              context,
              'Onaylar yalnızca uygulama açıkken geçerlidir. Aktarım yolu seçimi onay vermez.',
              'Consent lasts only while the app is in the foreground. Choosing a transport does not grant consent.',
            ),
          ),
          const SizedBox(height: 12),
          if (ref.watch(sourceSmsPreRecordWarningProvider).valueOrNull == true)
            Semantics(
              liveRegion: true,
              child: Text(
                approvedText(
                  context,
                  'En az bir gelen SMS sunucu üzerinden aktarım için kaydedilemedi. Sunucu SMS aktarım yolu seçimini ve onayını kontrol edin; gerekirse gönderenden yeniden göndermesini isteyin.',
                  'At least one incoming SMS could not be recorded for server forwarding. Check the current server SMS transport and consent; ask the sender to resend if needed.',
                ),
              ),
            ),
          if (ref.watch(sourceSmsOutcomeUnconfirmedProvider).valueOrNull ==
              true)
            Semantics(
              liveRegion: true,
              child: Text(
                approvedText(
                  context,
                  'Bir SMS aktarımının sonucu doğrulanamadı.',
                  'An SMS forwarding result could not be confirmed.',
                ),
              ),
            ),
          Text(approvedText(context, 'SMS aktarım yolu', 'SMS transport')),
          ref
              .watch(sourceSmsTransportControllerProvider)
              .when(
                skipLoadingOnRefresh: false,
                skipLoadingOnReload: false,
                loading: () => Text(
                  approvedText(
                    context,
                    'Seçim yükleniyor…',
                    'Loading selection…',
                  ),
                ),
                error: (_, _) => Semantics(
                  liveRegion: true,
                  child: Text(
                    approvedText(
                      context,
                      'SMS seçimi kullanılamıyor.',
                      'SMS selection unavailable.',
                    ),
                  ),
                ),
                data: (selected) => _transportWriteFailed
                    ? Semantics(
                        liveRegion: true,
                        child: Text(
                          approvedText(
                            context,
                            'SMS seçimi kaydedilemedi. Durumu yenile.',
                            'Could not save SMS selection. Refresh status.',
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (selected == null)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                approvedText(
                                  context,
                                  'SMS aktarım yolu seçilmedi. Seçim yapılana kadar aktarım durur.',
                                  'No SMS transport selected. Forwarding is paused until you choose one.',
                                ),
                              ),
                            ),
                          RadioGroup<SourceSmsTransport>(
                            groupValue: selected,
                            onChanged: _busy
                                ? (_) {}
                                : (transport) async {
                                    if (transport == null ||
                                        transport == selected) {
                                      return;
                                    }
                                    setState(() => _busy = true);
                                    try {
                                      await ref.read(
                                        sourceSmsTransportSelectionProvider,
                                      )(transport);
                                    } catch (_) {
                                      if (mounted) {
                                        setState(
                                          () => _transportWriteFailed = true,
                                        );
                                      }
                                    }
                                    if (mounted) {
                                      setState(() => _busy = false);
                                    }
                                  },
                            child: Column(
                              children: [
                                for (final transport
                                    in SourceSmsTransport.values)
                                  RadioListTile<SourceSmsTransport>(
                                    value: transport,
                                    enabled: !_busy,
                                    title: Text(
                                      transport == SourceSmsTransport.legacy
                                          ? approvedText(
                                              context,
                                              'Yerel bağlantı',
                                              'Local connection',
                                            )
                                          : approvedText(
                                              context,
                                              'Sunucu',
                                              'Server',
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (selected == SourceSmsTransport.server &&
                              !ref
                                  .watch(sourcePurposeConsentControllerProvider)
                                  .granted(SourceConsentPurpose.smsObservation))
                            Text(
                              approvedText(
                                context,
                                'Sunucu SMS aktarımı uygulama açıkken verilen onay olmadan engellenir.',
                                'Server SMS forwarding is blocked without consent while the app is open.',
                              ),
                            ),
                        ],
                      ),
              ),
          const SizedBox(height: 12),
          Text(approvedText(context, 'Arama aktarım yolu', 'Call transport')),
          ref
              .watch(sourceCallTransportControllerProvider)
              .when(
                skipLoadingOnRefresh: false,
                skipLoadingOnReload: false,
                loading: () => Text(
                  approvedText(
                    context,
                    'Arama seçimi yükleniyor…',
                    'Loading call selection…',
                  ),
                ),
                error: (_, _) => Semantics(
                  liveRegion: true,
                  child: Text(
                    approvedText(
                      context,
                      'Arama seçimi kullanılamıyor.',
                      'Call selection unavailable.',
                    ),
                  ),
                ),
                data: (selected) => _callTransportWriteFailed
                    ? Semantics(
                        liveRegion: true,
                        child: Text(
                          approvedText(
                            context,
                            'Arama seçimi kaydedilemedi. Durumu yenile.',
                            'Could not save call selection. Refresh status.',
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (selected == null)
                            Text(
                              approvedText(
                                context,
                                'Seçim yapılmadığında mevcut yerel bağlantı kuralları uygulanır.',
                                'Without a selection, the existing local connection rules apply.',
                              ),
                            ),
                          RadioGroup<SourceCallTransport>(
                            groupValue: selected,
                            onChanged: _busy
                                ? (_) {}
                                : (choice) async {
                                    if (choice == null || choice == selected) {
                                      return;
                                    }
                                    setState(() => _busy = true);
                                    try {
                                      await ref.read(
                                        sourceCallTransportSelectionProvider,
                                      )(choice);
                                    } catch (_) {
                                      if (mounted) {
                                        setState(
                                          () =>
                                              _callTransportWriteFailed = true,
                                        );
                                      }
                                    }
                                    if (mounted) setState(() => _busy = false);
                                  },
                            child: Column(
                              children: [
                                for (final choice in SourceCallTransport.values)
                                  RadioListTile<SourceCallTransport>(
                                    value: choice,
                                    enabled: !_busy,
                                    title: Text(
                                      choice == SourceCallTransport.legacy
                                          ? approvedText(
                                              context,
                                              'Aramaları yerel bağlantıyla aktar',
                                              'Forward calls over local connection',
                                            )
                                          : approvedText(
                                              context,
                                              'Aramaları sunucuyla aktar',
                                              'Forward calls through server',
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (selected == SourceCallTransport.server)
                            Text(
                              approvedText(
                                context,
                                'Sunucu yolu yalnız uygulama açıkken onayla gelen aramayı aktarır. Arama durumu ve arayan bilgisi güncellemeleri henüz aktarılmaz.',
                                'With foreground consent, the server route forwards incoming ringing only. Call status and caller information updates are not yet forwarded.',
                              ),
                            ),
                        ],
                      ),
              ),
          for (final purpose in SourceConsentPurpose.values)
            Builder(
              builder: (context) {
                final consent = ref.watch(
                  sourcePurposeConsentControllerProvider,
                );
                final granted = consent.granted(purpose);
                final title = switch (purpose) {
                  SourceConsentPurpose.callObservation => approvedText(
                    context,
                    'Arama etkinliğini paylaş',
                    'Share call activity',
                  ),
                  SourceConsentPurpose.smsObservation => approvedText(
                    context,
                    'SMS paylaş',
                    'Share SMS',
                  ),
                  SourceConsentPurpose.smsReply => approvedText(
                    context,
                    'SMS yanıtlarına izin ver',
                    'Allow SMS replies',
                  ),
                  SourceConsentPurpose.callReject => approvedText(
                    context,
                    'Uzaktan arama reddine izin ver',
                    'Allow remote call rejection',
                  ),
                };
                return Column(
                  children: [
                    ApprovedRow(
                      title: title,
                      icon: Icons.privacy_tip_outlined,
                      status: Text(
                        granted
                            ? approvedText(
                                context,
                                'Onay verildi',
                                'Consent granted',
                              )
                            : approvedText(context, 'Onay yok', 'Not granted'),
                      ),
                      action: granted
                          ? approvedText(
                              context,
                              'Onayı geri çek',
                              'Withdraw consent',
                            )
                          : approvedText(context, 'Onay ver', 'Grant consent'),
                      onAction: _busy
                          ? null
                          : () async {
                              if (granted) {
                                consent.withdraw(purpose);
                                setState(() => _unavailable = null);
                                return;
                              }
                              setState(() {
                                _busy = true;
                                _unavailable = null;
                              });
                              final success = await consent.grant(purpose);
                              if (!context.mounted) return;
                              setState(() {
                                _busy = false;
                                _unavailable = success ? null : purpose;
                              });
                            },
                    ),
                    if (_unavailable == purpose)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          approvedText(
                            context,
                            'Onay şu anda kullanılamıyor. İzinleri, bağlantıyı ve güveni kontrol et.',
                            'Consent is unavailable. Check permissions, connection and trust.',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
        if (_settingsFailed)
          Semantics(
            liveRegion: true,
            child: Text(
              approvedText(
                context,
                'Ayarlar açılamadı.',
                'Could not open Settings.',
              ),
            ),
          ),
        TextButton(
          onPressed: _busy ? null : () => _refresh(),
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
