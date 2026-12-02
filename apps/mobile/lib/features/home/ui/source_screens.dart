import 'package:flutter/material.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/home/ui/source_privacy_overview_screen.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart'
    show SourcePermissionFact;
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum SourceProtection { active, needsAttention, disconnected }

class SourceStatusScreen extends StatelessWidget {
  const SourceStatusScreen({
    required this.state,
    required this.features,
    required this.onAttention,
    required this.onMain,
    this.mainName,
    this.notificationAccessGranted = false,
    this.permissionFacts,
    this.neutralStatus = false,
    this.mainStatus,
    this.onRetryMain,
    this.onRetry,
    this.onPairing,
    this.onRelayTest,
    this.onPermissions,
    this.onSignOut,
    this.onSettings,
    this.recovery,
    super.key,
  });
  final SourceProtection state;
  final Map<SourceCapability, ApprovedStatus> features;
  final String? mainName;
  final bool notificationAccessGranted;
  final Map<SourceCapability, SourcePermissionFact>? permissionFacts;
  final bool neutralStatus;
  final String? mainStatus;
  final VoidCallback? onRetryMain;
  final VoidCallback onAttention;
  final VoidCallback? onMain;
  final VoidCallback? onRetry;
  final VoidCallback? onPairing;
  final VoidCallback? onRelayTest;
  final VoidCallback? onPermissions;
  final VoidCallback? onSignOut;
  final VoidCallback? onSettings;
  final Widget? recovery;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      SourceProtection.active => (
        'Kaynak koruması etkin',
        'Source protection is active',
      ),
      SourceProtection.needsAttention => (
        'Bazı özellikler ayar gerektiriyor',
        'Some features need setup',
      ),
      SourceProtection.disconnected => (
        'Ana Telefon bağlantısı yok',
        'Main Phone is disconnected',
      ),
    };
    return ApprovedPage(
      title: approvedText(context, 'Durum', 'Status'),
      children: [
        ?recovery,
        Text(
          neutralStatus
              ? approvedText(
                  context,
                  'Bazı durumlar bilinmiyor',
                  'Some statuses are unknown',
                )
              : approvedText(context, tr, en),
        ),
        if (permissionFacts != null)
          Text(
            approvedText(
              context,
              'İletim durumu bilinmiyor.',
              'Forwarding status unknown.',
            ),
          ),
        if (onSettings != null)
          TextButton(
            onPressed: onSettings,
            child: Text(approvedText(context, 'Ayarlar', 'Settings')),
          ),
        if (onPermissions != null)
          TextButton(
            onPressed: onPermissions,
            child: Text(
              approvedText(context, 'Android izinleri', 'Android permissions'),
            ),
          ),
        if (onSignOut != null)
          TextButton(
            onPressed: onSignOut,
            child: Text(approvedText(context, 'Çıkış yap', 'Sign out')),
          ),
        if (onRelayTest != null)
          TextButton(
            onPressed: onRelayTest,
            child: Text(approvedText(context, 'Bağlantı testi', 'Relay test')),
          ),
        if (onPairing != null)
          TextButton(
            onPressed: onPairing,
            child: Text(
              approvedText(context, 'Eşleştirmeye devam et', 'Resume pairing'),
            ),
          ),
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
          ),
        if (state == SourceProtection.needsAttention && !neutralStatus)
          TextButton(
            onPressed: onAttention,
            child: Text(
              approvedText(
                context,
                'Eksik özellikleri gör',
                'Review missing features',
              ),
            ),
          ),
        ApprovedRow(
          title: mainName ?? approvedText(context, 'Ana Telefon', 'Main Phone'),
          icon: Icons.phone_android,
          status: mainStatus == null
              ? const FeatureStatusLabel(ApprovedStatus.unavailable)
              : Text(mainStatus!),
          action: onMain == null
              ? null
              : approvedText(context, 'Bağlantıyı gör', 'View connection'),
          onAction: onMain,
        ),
        if (onRetryMain != null)
          TextButton(
            onPressed: onRetryMain,
            child: Text(
              approvedText(
                context,
                'Ana Telefon bilgisini yeniden dene',
                'Retry Main information',
              ),
            ),
          ),
        SourceFeatureStatusList(
          features: features,
          permissionFacts: permissionFacts,
          notificationAccessGranted: notificationAccessGranted,
        ),
      ],
    );
  }
}

/// S02 is also embedded in S01; status never assumes that a missing permission
/// result is active.
class SourceFeatureStatusList extends StatelessWidget {
  const SourceFeatureStatusList({
    required this.features,
    this.notificationAccessGranted = false,
    this.permissionFacts,
    super.key,
  });
  final Map<SourceCapability, ApprovedStatus> features;
  final bool notificationAccessGranted;
  final Map<SourceCapability, SourcePermissionFact>? permissionFacts;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final capability in SourceCapability.values.take(5))
        ApprovedRow(
          title: capability.title(context),
          icon: capability.icon,
          description: capability == SourceCapability.apps
              ? _notificationAccessDescription(
                  context,
                  features[capability],
                  notificationAccessGranted,
                )
              : null,
          status: permissionFacts == null
              ? FeatureStatusLabel(
                  features[capability] ?? ApprovedStatus.unavailable,
                )
              : _PermissionFactLabel(
                  permissionFacts![capability] ?? SourcePermissionFact.unknown,
                ),
        ),
    ],
  );
}

class _PermissionFactLabel extends StatelessWidget {
  const _PermissionFactLabel(this.fact);
  final SourcePermissionFact fact;
  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (fact) {
      SourcePermissionFact.checking => ('Kontrol ediliyor…', 'Checking…'),
      SourcePermissionFact.granted => ('İzin verildi', 'Permission granted'),
      SourcePermissionFact.denied => ('İzin verilmedi', 'Permission denied'),
      SourcePermissionFact.permanentlyDenied => (
        'Ayarlar gerekiyor',
        'Needs Settings',
      ),
      SourcePermissionFact.unknown => (
        'İzin durumu bilinmiyor',
        'Permission status unknown',
      ),
      SourcePermissionFact.unavailable => ('Kullanılamıyor', 'Unavailable'),
      SourcePermissionFact.readFailure => (
        'İzin durumu alınamadı',
        'Could not read permission status',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Text(approvedText(context, tr, en)),
    );
  }
}

String? _notificationAccessDescription(
  BuildContext context,
  ApprovedStatus? status,
  bool granted,
) {
  if (granted) {
    return approvedText(
      context,
      'Bildirim erişimi verildi; iletme durumu bilinmiyor.',
      'Notification access granted; forwarding status unknown.',
    );
  }
  if (status == ApprovedStatus.disabled) {
    return approvedText(
      context,
      'Bildirim erişimi kapalı. Ayarlar üzerinden açabilirsiniz.',
      'Notification access is off. You can enable it in Settings.',
    );
  }
  return null;
}

class SourceAttentionScreen extends StatelessWidget {
  const SourceAttentionScreen({
    required this.features,
    required this.onResolve,
    required this.onBack,
    this.notificationAccessGranted = false,
    this.permissionFacts,
    this.failedAction,
    this.busy = false,
    super.key,
  });
  final Map<SourceCapability, ApprovedStatus> features;
  final bool notificationAccessGranted;
  final Map<SourceCapability, SourcePermissionFact>? permissionFacts;
  final SourceCapability? failedAction;
  final bool busy;
  final ValueChanged<SourceCapability> onResolve;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final facts = permissionFacts;
    final hasDenied =
        facts == null ||
        facts.values.any(
          (fact) =>
              fact == SourcePermissionFact.denied ||
              fact == SourcePermissionFact.permanentlyDenied,
        );
    final checking =
        facts?.values.any((fact) => fact == SourcePermissionFact.checking) ??
        false;
    final uncertain =
        facts?.values.any(
          (fact) =>
              fact == SourcePermissionFact.unknown ||
              fact == SourcePermissionFact.unavailable ||
              fact == SourcePermissionFact.readFailure,
        ) ??
        false;
    return ApprovedPage(
      title: hasDenied
          ? approvedText(
              context,
              'Bazı özellikler ayar gerektiriyor',
              'Some features need setup',
            )
          : checking
          ? approvedText(
              context,
              'İzinler kontrol ediliyor…',
              'Checking permissions…',
            )
          : approvedText(context, 'İzin durumu', 'Permission status'),
      onBack: onBack,
      children: [
        if (!hasDenied)
          Semantics(
            liveRegion: true,
            child: Text(
              checking
                  ? approvedText(
                      context,
                      'İzin durumu kontrol ediliyor…',
                      'Checking permission status…',
                    )
                  : uncertain
                  ? approvedText(
                      context,
                      'Bazı izin durumları bilinmiyor.',
                      'Some permission statuses are unknown.',
                    )
                  : approvedText(
                      context,
                      'Şu anda bilinen eksik izin yok.',
                      'No known denied permissions right now.',
                    ),
            ),
          ),
        for (final entry in features.entries)
          if (permissionFacts == null
              ? entry.value != ApprovedStatus.active
              : permissionFacts![entry.key] == SourcePermissionFact.denied ||
                    permissionFacts![entry.key] ==
                        SourcePermissionFact.permanentlyDenied) ...[
            ApprovedRow(
              title: entry.key.title(context),
              description: entry.key == SourceCapability.apps
                  ? _notificationAccessDescription(
                          context,
                          entry.value,
                          notificationAccessGranted,
                        ) ??
                        entry.key.rationale(context)
                  : entry.key.rationale(context),
              icon: entry.key.icon,
              status: permissionFacts == null
                  ? FeatureStatusLabel(entry.value)
                  : _PermissionFactLabel(permissionFacts![entry.key]!),
              action: entry.value == ApprovedStatus.unavailable
                  ? null
                  : approvedText(context, 'Ayarları aç', 'Open Settings'),
              onAction: busy || entry.value == ApprovedStatus.unavailable
                  ? null
                  : () => onResolve(entry.key),
            ),
            if (failedAction == entry.key)
              RecoveryNotice(
                message: approvedText(
                  context,
                  'Ayarlar açılamadı. Tekrar dene.',
                  'Could not open Settings. Try again.',
                ),
              ),
          ],
      ],
    );
  }
}

class SourcePrivacyScreen extends StatelessWidget {
  const SourcePrivacyScreen({required this.onApps, this.onBack, super.key});

  final VoidCallback onApps;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => SourcePrivacyOverviewScreen(
    onBack: onBack ?? () => Navigator.of(context).maybePop(),
    onApps: onApps,
  );
}

class SelectedAppPresentation {
  const SelectedAppPresentation({
    required this.id,
    required this.name,
    required this.selected,
  });
  final String id;
  final String name;
  final bool selected;
}

enum AppSelectionState { loading, ready, failed }

class SelectedAppsScreen extends StatefulWidget {
  const SelectedAppsScreen({
    required this.apps,
    required this.state,
    required this.onChanged,
    required this.onRetry,
    super.key,
  });
  final List<SelectedAppPresentation> apps;
  final AppSelectionState state;
  final void Function(String id, bool selected) onChanged;
  final VoidCallback onRetry;

  @override
  State<SelectedAppsScreen> createState() => _SelectedAppsScreenState();
}

class _SelectedAppsScreenState extends State<SelectedAppsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final visible = widget.apps.where(
      (app) => app.name.toLowerCase().contains(_query.toLowerCase()),
    );
    return ApprovedPage(
      title: approvedText(context, 'Seçili uygulamalar', 'Selected apps'),
      children: [
        TextField(
          decoration: InputDecoration(
            labelText: approvedText(context, 'Uygulama ara', 'Search apps'),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 16),
        if (widget.state == AppSelectionState.loading)
          const ApprovedSkeleton()
        else ...[
          if (widget.state == AppSelectionState.failed)
            RecoveryNotice(
              message: approvedText(
                context,
                'Uygulamalar yüklenemedi.',
                'Couldn’t load apps.',
              ),
              action: approvedText(context, 'Yeniden dene', 'Retry'),
              onAction: widget.onRetry,
            ),
          if (visible.isEmpty && widget.state == AppSelectionState.ready)
            Text(
              approvedText(context, 'Arama sonucu yok.', 'No search results.'),
            ),
          for (final app in visible) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(app.name),
              value: app.selected,
              onChanged: (value) => widget.onChanged(app.id, value),
            ),
            const Divider(height: 1),
          ],
        ],
      ],
    );
  }
}

class ContentPrivacyScreen extends StatelessWidget {
  const ContentPrivacyScreen({
    required this.hidePreviews,
    required this.onChanged,
    super.key,
  });
  final bool hidePreviews;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'İçerik gizliliği', 'Content privacy'),
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          approvedText(context, 'Önizlemeleri gizle', 'Hide previews'),
        ),
        subtitle: Text(
          approvedText(
            context,
            'Etkinliklerin içeriğini bildirim önizlemelerinde gösterme.',
            'Keep activity content out of notification previews.',
          ),
        ),
        value: hidePreviews,
        onChanged: onChanged,
      ),
    ],
  );
}

class ConnectedMainScreen extends StatelessWidget {
  const ConnectedMainScreen({
    required this.name,
    required this.available,
    required this.onRemove,
    super.key,
  });
  final String? name;
  final bool available;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Ana Telefon bilgisi', 'Main information'),
    children: [
      ApprovedRow(
        title: name ?? approvedText(context, 'Ana Telefon', 'Main Phone'),
        icon: Icons.phone_android,
        status: FeatureStatusLabel(
          available ? ApprovedStatus.active : ApprovedStatus.unavailable,
        ),
      ),
      TextButton(
        onPressed: onRemove,
        child: Text(
          approvedText(
            context,
            'Mevcut bağlantıyı kaldır',
            'Remove current connection',
          ),
        ),
      ),
    ],
  );
}
