import 'package:flutter/material.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum PermissionPresentation {
  notRequested,
  granted,
  denied,
  permanentlyDenied,
  unavailable,
  unknown,
  checking,
  skipped,
  recommended,
}

enum SourceCapability {
  calls,
  sms,
  apps,
  service,
  contacts,
  battery,
  autoStart,
}

extension SourceCapabilityCopy on SourceCapability {
  String title(BuildContext context) {
    final (tr, en) = switch (this) {
      SourceCapability.calls => ('Arama izleme', 'Call monitoring'),
      SourceCapability.sms => (
        'SMS görüntüleme ve yanıtlama',
        'SMS viewing and replies',
      ),
      SourceCapability.apps => ('Uygulama bildirimleri', 'App notifications'),
      SourceCapability.service => (
        'Çalışma durumu bildirimi',
        'Service status notification',
      ),
      SourceCapability.contacts => ('Kişi adları', 'Contact names'),
      SourceCapability.battery => ('Pil optimizasyonu', 'Battery optimization'),
      SourceCapability.autoStart => ('Otomatik başlatma', 'Auto-start'),
    };
    return approvedText(context, tr, en);
  }

  String rationale(BuildContext context) {
    final (tr, en) = switch (this) {
      SourceCapability.calls => (
        'Gelen ve tamamlanan aramaları Ana Telefonunda göstermek için gereklidir.',
        'Needed to show incoming and completed calls on your Main Phone.',
      ),
      SourceCapability.sms => (
        'SMS’leri Ana Telefonda göstermek ve bu hat üzerinden yanıtlamak için gereklidir.',
        'Needed to show SMS on Main and reply using this phone’s line.',
      ),
      SourceCapability.apps => (
        'Yalnızca seçtiğin uygulamaların bildirimlerini aktarır.',
        'Forwards notifications only from apps you select.',
      ),
      SourceCapability.service => (
        'Kaynak özelliklerinin arka planda çalıştığını görünür tutar.',
        'Keeps Source background operation visible.',
      ),
      SourceCapability.contacts => (
        'Numara yerine kayıtlı kişi adlarını göstermek için isteğe bağlıdır.',
        'Optional; shows saved contact names instead of numbers.',
      ),
      SourceCapability.battery => (
        'Daha güvenilir arka plan çalışması için MirrorLine’ı pil kısıtlamalarından hariç tutabilirsin.',
        'For more reliable background operation, you can exclude MirrorLine from battery restrictions.',
      ),
      SourceCapability.autoStart => (
        'Telefonun destekliyorsa yeniden başlatmadan sonra MirrorLine’ın çalışmasına yardımcı olur.',
        'If supported by your phone, this helps MirrorLine run after restart.',
      ),
    };
    return approvedText(context, tr, en);
  }

  IconData get icon => switch (this) {
    SourceCapability.calls => Icons.call_outlined,
    SourceCapability.sms => Icons.sms_outlined,
    SourceCapability.apps => Icons.apps,
    SourceCapability.service => Icons.notifications_outlined,
    SourceCapability.contacts => Icons.contacts_outlined,
    SourceCapability.battery => Icons.battery_saver_outlined,
    SourceCapability.autoStart => Icons.restart_alt,
  };

  bool get usesSettings =>
      this == SourceCapability.apps ||
      this == SourceCapability.battery ||
      this == SourceCapability.autoStart;
}

class PermissionStatus extends StatelessWidget {
  const PermissionStatus(this.state, {this.permissionOnly = false, super.key});
  final PermissionPresentation state;
  final bool permissionOnly;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      PermissionPresentation.notRequested => ('Ayarlanmamış', 'Set up'),
      PermissionPresentation.permanentlyDenied => (
        'Ayarlar gerekiyor',
        'Needs Settings',
      ),
      PermissionPresentation.checking => ('Kontrol ediliyor…', 'Checking…'),
      PermissionPresentation.unknown => ('Durum bilinmiyor', 'Status unknown'),
      PermissionPresentation.granted when permissionOnly => (
        'İzin verildi',
        'Permission granted',
      ),
      PermissionPresentation.skipped => ('Etkinleştirilmedi', 'Not enabled'),
      PermissionPresentation.recommended => (
        'Önerilen işlem',
        'Recommended action',
      ),
      _ => ('', ''),
    };
    if (en.isNotEmpty) {
      return Semantics(
        liveRegion: true,
        child: Text(approvedText(context, tr, en)),
      );
    }
    return FeatureStatusLabel(switch (state) {
      PermissionPresentation.granted => ApprovedStatus.active,
      PermissionPresentation.denied => ApprovedStatus.disabled,
      _ => ApprovedStatus.unavailable,
    });
  }
}

/// MP01–MP02. Main has exactly one permission group: notifications.
class MainNotificationPermissionScreen extends StatelessWidget {
  const MainNotificationPermissionScreen({
    required this.onAllow,
    required this.onContinue,
    required this.onSettings,
    this.state = PermissionPresentation.notRequested,
    this.busy = false,
    this.settingsFailed = false,
    super.key,
  });
  final PermissionPresentation state;
  final bool busy;
  final bool settingsFailed;
  final VoidCallback onAllow;
  final VoidCallback onContinue;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(
      context,
      'Ana Telefon bildirimleri',
      'Main Phone notifications',
    ),
    children: [
      Text(
        approvedText(
          context,
          'Yeni çağrı, SMS ve uygulama etkinliklerinden haberdar olmak için bildirimlere izin ver. İstersen daha sonra Ayarlar’dan açabilirsin.',
          'Allow notifications to hear about new calls, SMS, and app activity. You can enable them later in Settings.',
        ),
      ),
      const SizedBox(height: 24),
      PermissionStatus(state),
      if (state == PermissionPresentation.denied ||
          state == PermissionPresentation.permanentlyDenied) ...[
        const SizedBox(height: 16),
        Text(
          approvedText(
            context,
            'Bildirimler kapalı. Uygulamayı kullanmaya devam edebilirsin.',
            'Notifications are off. You can continue using the app.',
          ),
        ),
      ],
      if (state == PermissionPresentation.notRequested ||
          state == PermissionPresentation.denied)
        ApprovedAction(
          label: approvedText(context, 'İzin ver', 'Allow'),
          onPressed: busy ? null : onAllow,
        ),
      if (settingsFailed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Ayarlar açılamadı.',
            'Could not open Settings.',
          ),
        ),
      if (state == PermissionPresentation.permanentlyDenied)
        ApprovedAction(
          label: approvedText(context, 'Ayarları aç', 'Open Settings'),
          onPressed: busy ? null : onSettings,
        ),
      TextButton(
        onPressed: busy ? null : onContinue,
        child: Text(
          state == PermissionPresentation.notRequested
              ? approvedText(context, 'Şimdi değil', 'Not now')
              : approvedText(context, 'Devam et', 'Continue'),
        ),
      ),
    ],
  );
}

/// SP02–SP08. Permission results are supplied by the UI service; a request
/// never marks a feature active optimistically, and denial never unpairs.
class SourceCapabilityPermissionScreen extends StatelessWidget {
  const SourceCapabilityPermissionScreen({
    required this.capability,
    required this.state,
    required this.onRequest,
    required this.onSettings,
    required this.onContinue,
    this.onSkip,
    this.onCheck,
    this.guidance,
    this.busy = false,
    this.actionFailed = false,
    this.permissionOnly = false,
    this.statusLabel,
    this.unavailableMessage,
    super.key,
  });
  final String? statusLabel;
  final String? unavailableMessage;
  final bool busy;
  final bool actionFailed;
  final bool permissionOnly;
  final SourceCapability capability;
  final PermissionPresentation state;
  final VoidCallback onRequest;
  final VoidCallback onSettings;
  final VoidCallback onContinue;
  final VoidCallback? onSkip;
  final VoidCallback? onCheck;
  final String? guidance;

  @override
  Widget build(BuildContext context) {
    final actionable =
        state != PermissionPresentation.granted &&
        state != PermissionPresentation.unavailable &&
        state != PermissionPresentation.unknown &&
        state != PermissionPresentation.checking;
    final settings =
        capability.usesSettings ||
        state == PermissionPresentation.permanentlyDenied;
    return ApprovedPage(
      title: capability.title(context),
      children: [
        Text(capability.rationale(context)),
        const SizedBox(height: 24),
        if (statusLabel != null)
          Semantics(liveRegion: true, child: Text(statusLabel!))
        else
          PermissionStatus(state, permissionOnly: permissionOnly),
        if (guidance != null) ...[const SizedBox(height: 16), Text(guidance!)],
        if (state == PermissionPresentation.unavailable) ...[
          const SizedBox(height: 16),
          Text(
            unavailableMessage ??
                approvedText(
                  context,
                  'Bu özellik bu cihazda kullanılamıyor. Diğer özellikleri kullanmaya devam edebilirsin.',
                  'This feature is unavailable on this device. You can keep using other features.',
                ),
          ),
        ],
        if (actionFailed)
          RecoveryNotice(
            message: approvedText(
              context,
              'İşlem tamamlanamadı. Tekrar dene.',
              'The action could not be completed. Try again.',
            ),
          ),
        if (state == PermissionPresentation.unknown && onCheck != null)
          ApprovedAction(
            label: approvedText(
              context,
              'Durumu yeniden kontrol et',
              'Check status again',
            ),
            onPressed: busy ? null : onCheck,
          ),
        if (actionable)
          ApprovedAction(
            label: settings
                ? approvedText(context, 'Ayarları aç', 'Open Settings')
                : approvedText(context, 'İzin ver', 'Allow'),
            onPressed: busy
                ? null
                : settings
                ? onSettings
                : onRequest,
          ),
        if (capability == SourceCapability.contacts &&
            onSkip != null &&
            state != PermissionPresentation.granted)
          TextButton(
            onPressed: busy || state == PermissionPresentation.checking
                ? null
                : onSkip,
            child: Text(approvedText(context, 'Atla', 'Skip')),
          ),
        TextButton(
          onPressed: busy ? null : onContinue,
          child: Text(approvedText(context, 'Devam et', 'Continue')),
        ),
      ],
    );
  }
}

/// SP01 / SP09. The map can describe fresh, partial, complete, and attention
/// states independently for each capability. Missing values are never active.
class SourcePermissionOverviewScreen extends StatelessWidget {
  const SourcePermissionOverviewScreen({
    required this.states,
    required this.onCapability,
    required this.onContinue,
    this.summary = false,
    this.title,
    this.availableCapabilities,
    this.permissionOnly = false,
    this.busy = false,
    this.statusLabels = const {},
    super.key,
  });
  final Map<SourceCapability, String> statusLabels;
  final Set<SourceCapability>? availableCapabilities;
  final bool permissionOnly;
  final bool busy;
  final Map<SourceCapability, PermissionPresentation> states;
  final ValueChanged<SourceCapability> onCapability;
  final VoidCallback onContinue;
  final bool summary;
  final String? title;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title:
        title ??
        (summary
            ? approvedText(context, 'Özellik özeti', 'Feature summary')
            : approvedText(
                context,
                'Kaynak özelliklerini ayarla',
                'Set up Source features',
              )),
    children: [
      Text(
        summary
            ? approvedText(
                context,
                'Bu liste izin ve ayar durumlarını gösterir; veri aktarımının çalıştığını doğrulamaz.',
                'This lists permission and settings states; it does not confirm that forwarding is working.',
              )
            : approvedText(
                context,
                'Yalnızca kullanmak istediğin özellikler için izin ver. Eksik izinleri daha sonra tamamlayabilirsin.',
                'Allow only the features you want to use. You can complete missing permissions later.',
              ),
      ),
      for (final capability in SourceCapability.values)
        ApprovedRow(
          title: capability.title(context),
          icon: capability.icon,
          status:
              availableCapabilities != null &&
                  !availableCapabilities!.contains(capability)
              ? Text(
                  approvedText(
                    context,
                    'Bu kurulumda daha sonra',
                    'Available in a later setup',
                  ),
                )
              : statusLabels.containsKey(capability)
              ? Text(statusLabels[capability]!)
              : PermissionStatus(
                  states[capability] ?? PermissionPresentation.notRequested,
                  permissionOnly: permissionOnly,
                ),
          action:
              availableCapabilities == null ||
                  availableCapabilities!.contains(capability)
              ? approvedText(context, 'Ayrıntıları gör', 'View details')
              : null,
          onAction: busy ? null : () => onCapability(capability),
        ),
      ApprovedAction(
        label: summary
            ? approvedText(context, 'Tamam', 'Done')
            : approvedText(context, 'Devam et', 'Continue'),
        onPressed: busy ? null : onContinue,
      ),
    ],
  );
}
