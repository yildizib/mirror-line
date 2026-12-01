import 'package:flutter/material.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum SourceProtection { active, needsAttention, disconnected }

class SourceStatusScreen extends StatelessWidget {
  const SourceStatusScreen({
    required this.state,
    required this.features,
    required this.onAttention,
    required this.onMain,
    this.mainName,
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
        Text(approvedText(context, tr, en)),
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
        if (state == SourceProtection.needsAttention)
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
          status: const FeatureStatusLabel(ApprovedStatus.unavailable),
          action: onMain == null
              ? null
              : approvedText(context, 'Bağlantıyı gör', 'View connection'),
          onAction: onMain,
        ),
        SourceFeatureStatusList(features: features),
      ],
    );
  }
}

/// S02 is also embedded in S01; status never assumes that a missing permission
/// result is active.
class SourceFeatureStatusList extends StatelessWidget {
  const SourceFeatureStatusList({required this.features, super.key});
  final Map<SourceCapability, ApprovedStatus> features;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final capability in SourceCapability.values.take(5))
        ApprovedRow(
          title: capability.title(context),
          icon: capability.icon,
          status: FeatureStatusLabel(
            features[capability] ?? ApprovedStatus.unavailable,
          ),
        ),
    ],
  );
}

class SourceAttentionScreen extends StatelessWidget {
  const SourceAttentionScreen({
    required this.features,
    required this.onResolve,
    required this.onBack,
    super.key,
  });
  final Map<SourceCapability, ApprovedStatus> features;
  final ValueChanged<SourceCapability> onResolve;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(
      context,
      'Bazı özellikler ayar gerektiriyor',
      'Some features need setup',
    ),
    onBack: onBack,
    children: [
      for (final entry in features.entries)
        if (entry.value != ApprovedStatus.active)
          ApprovedRow(
            title: entry.key.title(context),
            description: entry.key.rationale(context),
            icon: entry.key.icon,
            status: FeatureStatusLabel(entry.value),
            action: entry.value == ApprovedStatus.unavailable
                ? null
                : approvedText(context, 'Ayarları aç', 'Open Settings'),
            onAction: () => onResolve(entry.key),
          ),
    ],
  );
}

class SourcePrivacyScreen extends StatelessWidget {
  const SourcePrivacyScreen({
    required this.sharing,
    required this.onSharingChanged,
    required this.onApps,
    required this.onContentPrivacy,
    super.key,
  });
  final Map<SourceCapability, bool> sharing;
  final void Function(SourceCapability, bool) onSharingChanged;
  final VoidCallback onApps;
  final VoidCallback onContentPrivacy;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Gizlilik', 'Privacy'),
    children: [
      for (final capability in SourceCapability.values.take(3))
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(capability.title(context)),
          subtitle: Text(capability.rationale(context)),
          value: sharing[capability] ?? false,
          onChanged: (enabled) => onSharingChanged(capability, enabled),
        ),
      ApprovedRow(
        title: approvedText(context, 'Seçili uygulamalar', 'Selected apps'),
        icon: Icons.apps,
        action: approvedText(context, 'Uygulamaları seç', 'Choose apps'),
        onAction: onApps,
      ),
      ApprovedRow(
        title: approvedText(context, 'İçerik gizliliği', 'Content privacy'),
        icon: Icons.visibility_off_outlined,
        action: approvedText(context, 'Düzenle', 'Edit'),
        onAction: onContentPrivacy,
      ),
    ],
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
