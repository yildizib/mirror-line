import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum SettingsRole { main, source }

enum SettingsDestination {
  account,
  notifications,
  privacy,
  language,
  history,
  updates,
  diagnostics,
  security,
  signOut,
  mainInformation,
  permissions,
  reliability,
  selectedApps,
  sourcePrivacy,
  removeConnection,
}

extension SettingsDestinationCopy on SettingsDestination {
  String title(BuildContext context) {
    final (tr, en) = switch (this) {
      SettingsDestination.account => (
        'Hesap ve güvenlik',
        'Account and security',
      ),
      SettingsDestination.notifications => (
        'Bildirim tercihleri',
        'Notification preferences',
      ),
      SettingsDestination.privacy => (
        'Gizlilik ve görünüm',
        'Privacy and appearance',
      ),
      SettingsDestination.language => ('Dil', 'Language'),
      SettingsDestination.history => (
        'Depolama ve geçmiş',
        'Storage and history',
      ),
      SettingsDestination.updates => (
        'Güncellemeleri kontrol et',
        'Check for updates',
      ),
      SettingsDestination.diagnostics => (
        'Gelişmiş tanılama',
        'Advanced diagnostics',
      ),
      SettingsDestination.security => (
        'Anahtarlar ve eşitleme güvenliği',
        'Keys and sync security',
      ),
      SettingsDestination.signOut => ('Çıkış yap', 'Sign out'),
      SettingsDestination.mainInformation => (
        'Ana Telefon bilgisi',
        'Main information',
      ),
      SettingsDestination.permissions => (
        'Android izinleri',
        'Android permissions',
      ),
      SettingsDestination.reliability => (
        'Pil ve otomatik başlatma',
        'Battery and auto-start',
      ),
      SettingsDestination.selectedApps => (
        'Seçili uygulamalar',
        'Selected apps',
      ),
      SettingsDestination.sourcePrivacy => ('Gizlilik', 'Privacy'),
      SettingsDestination.removeConnection => (
        'Bağlantıyı kaldır',
        'Remove connection',
      ),
    };
    return approvedText(context, tr, en);
  }

  IconData get icon => switch (this) {
    SettingsDestination.account => Icons.person_outline,
    SettingsDestination.notifications => Icons.notifications_outlined,
    SettingsDestination.privacy => Icons.visibility_off_outlined,
    SettingsDestination.language => Icons.language,
    SettingsDestination.history => Icons.history,
    SettingsDestination.updates => Icons.system_update,
    SettingsDestination.diagnostics => Icons.fact_check_outlined,
    SettingsDestination.security => Icons.shield_outlined,
    SettingsDestination.signOut => Icons.logout,
    SettingsDestination.mainInformation => Icons.phone_android,
    SettingsDestination.permissions => Icons.verified_user_outlined,
    SettingsDestination.reliability => Icons.battery_saver_outlined,
    SettingsDestination.selectedApps => Icons.apps,
    SettingsDestination.sourcePrivacy => Icons.privacy_tip_outlined,
    SettingsDestination.removeConnection => Icons.link_off,
  };
}

/// MS01 / SS01 use explicit role lists, so Source-only controls cannot leak
/// into Main settings.
class RoleSettingsScreen extends StatelessWidget {
  const RoleSettingsScreen({
    required this.role,
    required this.onOpen,
    this.availableDestinations,
    this.destinationSummaries = const {},
    this.onBack,
    super.key,
  });
  final SettingsRole role;
  final ValueChanged<SettingsDestination> onOpen;
  final Set<SettingsDestination>? availableDestinations;
  final Map<SettingsDestination, String> destinationSummaries;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final destinations = role == SettingsRole.main
        ? const [
            SettingsDestination.account,
            SettingsDestination.notifications,
            SettingsDestination.privacy,
            SettingsDestination.language,
            SettingsDestination.history,
            SettingsDestination.updates,
            SettingsDestination.diagnostics,
            SettingsDestination.security,
            SettingsDestination.signOut,
          ]
        : const [
            SettingsDestination.mainInformation,
            SettingsDestination.permissions,
            SettingsDestination.reliability,
            SettingsDestination.selectedApps,
            SettingsDestination.sourcePrivacy,
            SettingsDestination.history,
            SettingsDestination.language,
            SettingsDestination.updates,
            SettingsDestination.diagnostics,
            SettingsDestination.security,
            SettingsDestination.removeConnection,
            SettingsDestination.signOut,
          ];
    final rows = <Widget>[];
    for (final destination in destinations) {
      final available = availableDestinations?.contains(destination) ?? true;
      final unavailableReason =
          destination == SettingsDestination.removeConnection
          ? approvedText(
              context,
              'Doğrulanmış yetkilendirme desteklenene kadar kullanılamıyor.',
              'Unavailable until verified authorization is supported.',
            )
          : approvedText(
              context,
              'Bu sürümde kullanılamıyor.',
              'Unavailable in this version.',
            );
      rows.add(
        SettingsNavigationRow(
          title: destination.title(context),
          icon: destination.icon,
          destructive:
              destination == SettingsDestination.signOut ||
              destination == SettingsDestination.removeConnection,
          summary: available
              ? destinationSummaries[destination]
              : unavailableReason,
          onTap: available ? () => onOpen(destination) : null,
        ),
      );
    }
    return ApprovedPage(
      title: approvedText(context, 'Ayarlar', 'Settings'),
      onBack: onBack,
      children: rows,
    );
  }
}

class SettingsNavigationRow extends StatelessWidget {
  const SettingsNavigationRow({
    required this.title,
    required this.icon,
    required this.onTap,
    this.summary,
    this.destructive = false,
    super.key,
  });
  final String title;
  final String? summary;
  final IconData icon;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabled: onTap != null,
          leading: Icon(icon),
          title: Text(
            title,
            style: destructive && onTap != null
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
          ),
          subtitle: summary == null ? null : Text(summary!),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
      const Divider(height: 1),
    ],
  );
}

class NotificationPreferencesScreen extends StatelessWidget {
  const NotificationPreferencesScreen({
    required this.calls,
    required this.sms,
    required this.apps,
    required this.permission,
    required this.onChanged,
    required this.onSettings,
    super.key,
  });
  final bool calls;
  final bool sms;
  final bool apps;
  final PermissionPresentation permission;
  final void Function(SourceCapability, bool) onChanged;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.notifications.title(context),
    children: [
      PermissionStatus(permission),
      if (permission != PermissionPresentation.granted)
        TextButton(
          onPressed: onSettings,
          child: Text(approvedText(context, 'Ayarları aç', 'Open Settings')),
        ),
      for (final entry in {
        SourceCapability.calls: calls,
        SourceCapability.sms: sms,
        SourceCapability.apps: apps,
      }.entries)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.key.title(context)),
          value: entry.value,
          onChanged: (value) => onChanged(entry.key, value),
        ),
    ],
  );
}

class PrivacyAppearanceScreen extends StatelessWidget {
  const PrivacyAppearanceScreen({
    required this.hidePreviews,
    required this.onHidePreviews,
    super.key,
  });
  final bool hidePreviews;
  final ValueChanged<bool> onHidePreviews;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.privacy.title(context),
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          approvedText(context, 'Önizlemeleri gizle', 'Hide previews'),
        ),
        value: hidePreviews,
        onChanged: onHidePreviews,
      ),
      ApprovedRow(
        title: approvedText(context, 'Görünüm', 'Appearance'),
        description: approvedText(context, 'Açık tema', 'Light theme'),
        icon: Icons.light_mode_outlined,
      ),
    ],
  );
}

class HistorySummary extends StatelessWidget {
  const HistorySummary({
    required this.summary,
    this.recordCount,
    this.countLoading = false,
    this.countFailed = false,
    this.onRefresh,
    this.databaseBytes,
    this.sizeLoading = false,
    this.sizeFailed = false,
    this.onRefreshSize,
    super.key,
  });

  final String summary;
  final int? recordCount;
  final bool countLoading;
  final bool countFailed;
  final VoidCallback? onRefresh;
  final int? databaseBytes;
  final bool sizeLoading;
  final bool sizeFailed;
  final VoidCallback? onRefreshSize;

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    var value = bytes.toDouble();
    const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(1)} ${units[unit]}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(summary),
      if (countLoading)
        Semantics(
          liveRegion: true,
          child: Text(
            approvedText(
              context,
              'Alınan bildirim özeti yükleniyor…',
              'Loading received notification summary…',
            ),
          ),
        )
      else if (countFailed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Alınan bildirim sayısı yüklenemedi.',
            'Couldn’t load received notification count.',
          ),
          action: approvedText(context, 'Özeti yeniden dene', 'Retry summary'),
          onAction: onRefresh,
        )
      else if (recordCount != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            approvedText(
              context,
              'Bu hesap ve cihazda alınan bildirim: $recordCount',
              'Received notifications for this account and device: $recordCount',
            ),
          ),
        ),
        TextButton(
          onPressed: onRefresh,
          child: Text(approvedText(context, 'Özeti yenile', 'Refresh summary')),
        ),
      ],
      const SizedBox(height: 12),
      Text(
        approvedText(
          context,
          'Bu boyut yerel veritabanı dosyalarını kapsar; yalnızca geçmişi veya uygulamanın toplam depolama alanını göstermez. Geçmişi temizlemek dosyaları hemen küçültmeyebilir.',
          'This covers local database files, not history alone or total app storage. Clearing history may not shrink these files immediately.',
        ),
      ),
      if (sizeLoading)
        Semantics(
          liveRegion: true,
          child: Text(
            approvedText(
              context,
              'Yerel veritabanı dosyalarının boyutu yükleniyor…',
              'Loading size of local database files…',
            ),
          ),
        )
      else if (sizeFailed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Yerel veritabanı dosyalarının boyutu yüklenemedi.',
            'Couldn’t load size of local database files.',
          ),
          action: approvedText(
            context,
            'Veritabanı boyutunu yeniden dene',
            'Retry database size',
          ),
          onAction: onRefreshSize,
        )
      else if (databaseBytes != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            approvedText(
              context,
              'Son kontrolde yerel veritabanı dosyalarının boyutu: ${_formatBytes(databaseBytes!)}',
              'Size of local database files at last check: ${_formatBytes(databaseBytes!)}',
            ),
          ),
        ),
        TextButton(
          onPressed: onRefreshSize,
          child: Text(
            approvedText(
              context,
              'Veritabanı boyutunu yenile',
              'Refresh database size',
            ),
          ),
        ),
      ],
    ],
  );
}

class HistorySettingsScreen extends StatelessWidget {
  const HistorySettingsScreen({
    required this.days,
    required this.summary,
    required this.onDaysChanged,
    required this.onClear,
    this.onBack,
    this.processing = false,
    this.failureMessages = const [],
    this.successMessage,
    this.recordCount,
    this.countLoading = false,
    this.countFailed = false,
    this.onRefreshSummary,
    this.databaseBytes,
    this.sizeLoading = false,
    this.sizeFailed = false,
    this.onRefreshSize,
    super.key,
  }) : assert(days == 7 || days == 30 || days == 90 || days == 180);
  final int days;
  final String summary;
  final ValueChanged<int> onDaysChanged;
  final VoidCallback onClear;
  final VoidCallback? onBack;
  final bool processing;
  final List<String> failureMessages;
  final String? successMessage;
  final int? recordCount;
  final bool countLoading;
  final bool countFailed;
  final VoidCallback? onRefreshSummary;
  final int? databaseBytes;
  final bool sizeLoading;
  final bool sizeFailed;
  final VoidCallback? onRefreshSize;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.history.title(context),
    onBack: onBack,
    children: [
      HistorySummary(
        summary: summary,
        recordCount: recordCount,
        countLoading: countLoading,
        countFailed: countFailed,
        onRefresh: onRefreshSummary,
        databaseBytes: databaseBytes,
        sizeLoading: sizeLoading,
        sizeFailed: sizeFailed,
        onRefreshSize: onRefreshSize,
      ),
      const SizedBox(height: 16),
      Text(
        approvedText(
          context,
          'Alınan bildirimleri sakla',
          'Keep received notifications',
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final value in [7, 30, 90, 180])
            ChoiceChip(
              label: Text(approvedText(context, '$value gün', '$value days')),
              selected: days == value,
              onSelected: processing ? null : (_) => onDaysChanged(value),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text(
        approvedText(
          context,
          'Bu saklama seçimi, yedi günlük teslim süresini veya sekiz günlük tekrar korumasını değiştirmez.',
          'This retention setting does not change the seven-day delivery window or eight-day duplicate protection.',
        ),
      ),
      for (final message in failureMessages) RecoveryNotice(message: message),
      if (successMessage != null)
        InlineMessage(message: successMessage!, tone: MessageTone.success),
      ApprovedAction(
        label: approvedText(
          context,
          'Alınan bildirimleri temizle',
          'Clear received notifications',
        ),
        busy: processing,
        onPressed: () => showDialog<void>(
          context: context,
          builder: (dialogContext) => SecurityConfirmationDialog(
            title: approvedText(
              context,
              'Alınan bildirimleri temizle?',
              'Clear received notifications?',
            ),
            consequences: approvedText(
              context,
              'Yalnızca bu hesap ve cihazın aldığı uygulama bildirimleri silinecek. Önceki yerel kayıtlar, diğer hesapların geçmişi ve eşleştirme korunur.',
              'Only received app notifications for this account and device will be deleted. Earlier local records, other accounts’ history and pairing are kept.',
            ),
            confirmLabel: approvedText(context, 'Temizle', 'Clear'),
            onCancel: () => Navigator.pop(dialogContext),
            onConfirm: () {
              if (!dialogContext.mounted ||
                  ModalRoute.of(dialogContext)?.isCurrent != true) {
                return;
              }
              Navigator.pop(dialogContext);
              onClear();
            },
          ),
        ),
      ),
    ],
  );
}

class AccountSecuritySettingsScreen extends StatelessWidget {
  const AccountSecuritySettingsScreen({
    required this.email,
    required this.verified,
    required this.onSessions,
    required this.onActivity,
    required this.onPassword,
    required this.onReplaceMain,
    super.key,
  });
  final String email;
  final bool verified;
  final VoidCallback onSessions;
  final VoidCallback onActivity;
  final VoidCallback onPassword;
  final VoidCallback onReplaceMain;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.account.title(context),
    children: [
      ApprovedRow(
        title: email,
        icon: Icons.mail_outline,
        status: Text(
          verified
              ? approvedText(context, 'E-posta doğrulandı.', 'Email verified.')
              : approvedText(
                  context,
                  'E-posta doğrulaması bekleniyor.',
                  'Email verification pending.',
                ),
        ),
      ),
      SettingsNavigationRow(
        title: approvedText(context, 'Etkin oturumlar', 'Active sessions'),
        icon: Icons.devices,
        onTap: onSessions,
      ),
      SettingsNavigationRow(
        title: approvedText(context, 'Güvenlik etkinliği', 'Security activity'),
        icon: Icons.history,
        onTap: onActivity,
      ),
      SettingsNavigationRow(
        title: approvedText(context, 'Parolayı değiştir', 'Change password'),
        icon: Icons.lock_outline,
        onTap: onPassword,
      ),
      SettingsNavigationRow(
        title: approvedText(
          context,
          'Ana Telefonu değiştir',
          'Replace Main Phone',
        ),
        icon: Icons.phonelink_setup,
        onTap: onReplaceMain,
      ),
    ],
  );
}

class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({
    required this.language,
    required this.onChanged,
    this.pending = false,
    this.onRetry,
    this.onBack,
    super.key,
  });
  final String language;
  final ValueChanged<String> onChanged;
  final bool pending;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.language.title(context),
    onBack: onBack,
    children: [
      for (final entry in {'tr': 'Türkçe', 'en': 'English'}.entries)
        MergeSemantics(
          child: Semantics(
            label: pending ? entry.value : null,
            checked: language == entry.key,
            inMutuallyExclusiveGroup: true,
            enabled: pending ? false : null,
            child: ExcludeSemantics(
              excluding: pending,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                title: Text(entry.value),
                selected: language == entry.key,
                trailing: language == entry.key
                    ? const Icon(Icons.check)
                    : null,
                onTap: pending ? null : () => onChanged(entry.key),
              ),
            ),
          ),
        ),
      if (pending)
        Semantics(
          liveRegion: true,
          child: Text(approvedText(context, 'Kaydediliyor…', 'Saving…')),
        ),
      if (onRetry != null)
        RecoveryNotice(
          message: approvedText(
            context,
            'Dil tercihi kaydedilemedi.',
            'Couldn’t save the language preference.',
          ),
          action: approvedText(context, 'Yeniden dene', 'Retry'),
          onAction: onRetry!,
        ),
    ],
  );
}

enum UpdatePresentation { checking, current, available, failed }

class UpdateStatusScreen extends StatelessWidget {
  const UpdateStatusScreen({
    required this.installedVersion,
    required this.state,
    required this.onRetry,
    required this.onUpdate,
    required this.onLater,
    this.availableVersion,
    super.key,
  });
  final String installedVersion;
  final String? availableVersion;
  final UpdatePresentation state;
  final VoidCallback onRetry;
  final VoidCallback onUpdate;

  /// The offered version is passed back; Later must defer this exact version.
  final ValueChanged<String> onLater;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.updates.title(context),
    children: [
      Text(
        approvedText(
          context,
          'Yüklü sürüm: $installedVersion',
          'Installed version: $installedVersion',
        ),
      ),
      const SizedBox(height: 16),
      if (state == UpdatePresentation.checking) ...[
        Text(
          approvedText(
            context,
            'Güncellemeler kontrol ediliyor…',
            'Checking for updates…',
          ),
        ),
        const ApprovedSkeleton(shape: SkeletonShape.form),
      ],
      if (state == UpdatePresentation.current)
        Text(
          approvedText(
            context,
            'MirrorLine güncel.',
            'MirrorLine is up to date.',
          ),
        ),
      if (state == UpdatePresentation.failed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Güncellemeler kontrol edilemedi.',
            'Couldn’t check for updates.',
          ),
          action: approvedText(context, 'Yeniden dene', 'Retry'),
          onAction: onRetry,
        ),
      if (state == UpdatePresentation.available) ...[
        Text(
          approvedText(
            context,
            'MirrorLine’ın yeni bir sürümü mevcut.',
            'A new version of MirrorLine is available.',
          ),
        ),
        if (availableVersion != null) Text(availableVersion!),
        ApprovedAction(
          label: approvedText(context, 'Güncelle', 'Update'),
          onPressed: availableVersion == null ? null : onUpdate,
        ),
        TextButton(
          onPressed: availableVersion == null
              ? null
              : () => onLater(availableVersion!),
          child: Text(approvedText(context, 'Daha sonra', 'Later')),
        ),
      ],
    ],
  );
}

/// A10: non-modal, no update failure is shown during automatic checks.
class OptionalUpdateBanner extends StatelessWidget {
  const OptionalUpdateBanner({
    required this.version,
    required this.onUpdate,
    required this.onLater,
    this.dismissed = false,
    super.key,
  });
  final String version;
  final VoidCallback onUpdate;
  final ValueChanged<String> onLater;
  final bool dismissed;

  @override
  Widget build(BuildContext context) => dismissed
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineMessage(
              message: approvedText(
                context,
                'MirrorLine’ın yeni bir sürümü mevcut.',
                'A new version of MirrorLine is available.',
              ),
              tone: MessageTone.neutral,
            ),
            Text(version),
            Wrap(
              children: [
                TextButton(
                  onPressed: onUpdate,
                  child: Text(approvedText(context, 'Güncelle', 'Update')),
                ),
                TextButton(
                  onPressed: () => onLater(version),
                  child: Text(approvedText(context, 'Daha sonra', 'Later')),
                ),
              ],
            ),
          ],
        );
}

/// Only typed capability states are accepted. Neither raw log lines nor
/// transport identifiers can be injected into the displayed report.
class SafeDiagnosticsScreen extends StatelessWidget {
  const SafeDiagnosticsScreen({
    required this.role,
    required this.features,
    required this.onCopy,
    this.copied = false,
    super.key,
  });
  final SettingsRole role;
  final Map<SourceCapability, ApprovedStatus> features;
  final VoidCallback onCopy;
  final bool copied;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.diagnostics.title(context),
    children: [
      Text(
        role == SettingsRole.main
            ? approvedText(context, 'Ana Telefon', 'Main Phone')
            : approvedText(context, 'Kaynak Telefon', 'Source Phone'),
      ),
      for (final entry in features.entries)
        ApprovedRow(
          title: entry.key.title(context),
          icon: entry.key.icon,
          status: FeatureStatusLabel(entry.value),
        ),
      ApprovedAction(
        label: approvedText(context, 'Raporu kopyala', 'Copy report'),
        onPressed: onCopy,
      ),
      if (copied)
        InlineMessage(
          message: approvedText(context, 'Rapor kopyalandı.', 'Report copied.'),
          tone: MessageTone.success,
        ),
    ],
  );
}

class SignOutConfirmationScreen extends StatelessWidget {
  const SignOutConfirmationScreen({
    required this.role,
    required this.onConfirm,
    required this.onCancel,
    this.processing = false,
    this.failed = false,
    super.key,
  });
  final SettingsRole role;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool processing;
  final bool failed;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(
      context,
      'Çıkış yapmak istiyor musun?',
      'Do you want to sign out?',
    ),
    children: [
      Text(
        role == SettingsRole.main
            ? approvedText(
                context,
                'Bu Ana Telefonda yeni etkinlikleri göremezsin.',
                'You won’t see new activity on this Main Phone.',
              )
            : approvedText(
                context,
                'Bu telefondaki hesap oturumu kaldırılacak. Mevcut Android izinleri değişmez; bunları Android ayarlarından gözden geçirebilirsin. Aktarım durumu doğrulanmadı.',
                'The account session on this phone will be removed. Existing Android permissions remain unchanged and can be reviewed in Android settings. Forwarding status is not verified.',
              ),
      ),
      if (failed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Bu telefondaki oturum temizlenemedi. Yeniden dene.',
            'Couldn’t clear the session on this phone. Try again.',
          ),
        ),
      TextButton(
        onPressed: processing || failed ? null : onCancel,
        child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
      ),
      ApprovedAction(
        label: SettingsDestination.signOut.title(context),
        onPressed: onConfirm,
        busy: processing,
        destructive: true,
      ),
    ],
  );
}

class ReliabilitySettingsScreen extends StatelessWidget {
  const ReliabilitySettingsScreen({
    required this.battery,
    required this.autoStart,
    required this.onOpen,
    this.guidance,
    super.key,
  });
  final PermissionPresentation battery;
  final PermissionPresentation autoStart;
  final String? guidance;
  final ValueChanged<SourceCapability> onOpen;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: SettingsDestination.reliability.title(context),
    children: [
      if (guidance != null) Text(guidance!),
      for (final entry in {
        SourceCapability.battery: battery,
        SourceCapability.autoStart: autoStart,
      }.entries)
        ApprovedRow(
          title: entry.key.title(context),
          description: entry.key.rationale(context),
          icon: entry.key.icon,
          status: PermissionStatus(entry.value),
          action: entry.value == PermissionPresentation.unavailable
              ? null
              : approvedText(context, 'Ayarları aç', 'Open Settings'),
          onAction: () => onOpen(entry.key),
        ),
    ],
  );
}

enum KeySecurityPresentation {
  current,
  rotationDue,
  awaitingAcknowledgement,
  recoveryRequired,
}

class KeysSyncSecurityScreen extends StatelessWidget {
  const KeysSyncSecurityScreen({
    required this.state,
    required this.onRotate,
    required this.onRecover,
    this.lastRotation,
    this.processing = false,
    this.actionAvailable = true,
    super.key,
  });
  final KeySecurityPresentation state;
  final DateTime? lastRotation;
  final VoidCallback onRotate;
  final VoidCallback onRecover;
  final bool processing;
  final bool actionAvailable;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      KeySecurityPresentation.current => (
        'Güvenlik güncel',
        'Security is current',
      ),
      KeySecurityPresentation.rotationDue => (
        'Güvenlik anahtarlarını yenile',
        'Renew security keys',
      ),
      KeySecurityPresentation.awaitingAcknowledgement => (
        'Diğer telefonların onayı bekleniyor',
        'Waiting for other phones to acknowledge',
      ),
      KeySecurityPresentation.recoveryRequired => (
        'Güvenliği yeniden doğrula',
        'Verify security again',
      ),
    };
    return ApprovedPage(
      title: SettingsDestination.security.title(context),
      children: [
        Text(approvedText(context, tr, en)),
        if (lastRotation != null)
          Text(localActivityTime(context, lastRotation!)),
        const SizedBox(height: 16),
        Text(
          approvedText(
            context,
            'Güvenlik anahtarları 90 günde bir yenilenir. Teslim bekleyen etkinlikler yedi gün, tekrar koruması sekiz gün saklanır.',
            'Security keys are renewed every 90 days. Pending activity is kept for seven days; duplicate protection lasts eight days.',
          ),
        ),
        if (state == KeySecurityPresentation.awaitingAcknowledgement) ...[
          const SizedBox(height: 16),
          Text(
            approvedText(
              context,
              'Yenileme, onaylar tamamlandığında veya en geç 24 saatte etkinleşir. Önceki doğrulama 14 gün desteklenir.',
              'Renewal activates when acknowledgements complete or within 24 hours. Previous verification remains supported for 14 days.',
            ),
          ),
        ],
        if (!actionAvailable)
          RecoveryNotice(
            message: approvedText(
              context,
              'Bu işlem şu anda kullanılamıyor.',
              'This action is currently unavailable.',
            ),
          ),
        if (state != KeySecurityPresentation.awaitingAcknowledgement)
          ApprovedAction(
            label: state == KeySecurityPresentation.recoveryRequired
                ? approvedText(context, 'Kurtarmayı başlat', 'Start recovery')
                : approvedText(
                    context,
                    'Güvenlik anahtarlarını yenile',
                    'Renew security keys',
                  ),
            onPressed: !actionAvailable
                ? null
                : state == KeySecurityPresentation.recoveryRequired
                ? onRecover
                : onRotate,
            busy: processing,
          ),
      ],
    );
  }
}
