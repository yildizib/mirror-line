import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum EmptyPresentation { events, sources, selectedApps, search }

class ApprovedEmptyState extends StatelessWidget {
  const ApprovedEmptyState({
    required this.state,
    required this.onAction,
    super.key,
  });
  final EmptyPresentation state;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final (
      titleTr,
      titleEn,
      bodyTr,
      bodyEn,
      actionTr,
      actionEn,
    ) = switch (state) {
      EmptyPresentation.events => (
        'Henüz etkinlik yok',
        'No activity yet',
        'Kaynak Telefonlarından gelen çağrı, SMS ve bildirimler burada görünecek.',
        'Calls, SMS, and notifications from your Source Phones will appear here.',
        'Yeniden dene',
        'Retry',
      ),
      EmptyPresentation.sources => (
        'Henüz Kaynak Telefon yok',
        'No Source Phones yet',
        'Etkinliklerini burada görmek için bir Kaynak Telefon ekle.',
        'Add a Source Phone to see its activity here.',
        'Kaynak Telefon ekle',
        'Add Source Phone',
      ),
      EmptyPresentation.selectedApps => (
        'Seçili uygulama yok',
        'No selected apps',
        'Yalnızca seçtiğin uygulamaların bildirimleri aktarılır.',
        'Only notifications from apps you select are forwarded.',
        'Uygulamaları seç',
        'Choose apps',
      ),
      EmptyPresentation.search => (
        'Arama sonucu yok',
        'No search results',
        'Başka bir arama deneyebilirsin.',
        'You can try another search.',
        'Aramayı temizle',
        'Clear search',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          approvedText(context, titleTr, titleEn),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(approvedText(context, bodyTr, bodyEn)),
        ApprovedAction(
          label: approvedText(context, actionTr, actionEn),
          onPressed: onAction,
        ),
      ],
    );
  }
}

enum FullPageRecoveryState { authentication, contentUnavailable, unsupported }

class FullPageRecoveryScreen extends StatelessWidget {
  const FullPageRecoveryScreen({
    required this.state,
    required this.onRecover,
    super.key,
  });
  final FullPageRecoveryState state;
  final VoidCallback onRecover;

  @override
  Widget build(BuildContext context) {
    final (tr, en, actionTr, actionEn) = switch (state) {
      FullPageRecoveryState.authentication => (
        'Devam etmek için giriş yap.',
        'Sign in to continue.',
        'Giriş yap',
        'Sign in',
      ),
      FullPageRecoveryState.contentUnavailable => (
        'Bu içerik kullanılamıyor.',
        'This content is unavailable.',
        'Yeniden dene',
        'Retry',
      ),
      FullPageRecoveryState.unsupported => (
        'Bu özellik bu cihazda desteklenmiyor.',
        'This feature is not supported on this device.',
        'Geri',
        'Back',
      ),
    };
    return ApprovedPage(
      title: approvedText(context, tr, en),
      children: [
        ApprovedAction(
          label: approvedText(context, actionTr, actionEn),
          onPressed: onRecover,
        ),
      ],
    );
  }
}

enum PersistentNoticeState { cached, attention, updateAvailable }

class ApprovedPersistentBanner extends StatelessWidget {
  const ApprovedPersistentBanner({
    required this.state,
    required this.onResolve,
    super.key,
  });
  final PersistentNoticeState state;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      PersistentNoticeState.cached => (
        'Güncel veriye ulaşılamadı. Daha önce yüklenen içerik gösteriliyor.',
        'Couldn’t reach current data. Showing previously loaded content.',
      ),
      PersistentNoticeState.attention => (
        'Bazı özellikler ayar gerektiriyor',
        'Some features need setup',
      ),
      PersistentNoticeState.updateAvailable => (
        'MirrorLine’ın yeni bir sürümü mevcut.',
        'A new version of MirrorLine is available.',
      ),
    };
    return RecoveryNotice(
      message: approvedText(context, tr, en),
      action: approvedText(context, 'Ayrıntıları gör', 'View details'),
      onAction: onResolve,
    );
  }
}

enum SnackbarPresentation { success, neutral, warning }

SnackBar approvedSnackbar(
  BuildContext context, {
  required SnackbarPresentation state,
  required String message,
  String? action,
  VoidCallback? onAction,
}) => SnackBar(
  content: Semantics(
    liveRegion: true,
    child: InlineMessage(
      message: message,
      tone: switch (state) {
        SnackbarPresentation.success => MessageTone.success,
        SnackbarPresentation.neutral => MessageTone.neutral,
        SnackbarPresentation.warning => MessageTone.warning,
      },
    ),
  ),
  action: action != null && onAction != null
      ? SnackBarAction(label: action, onPressed: onAction)
      : null,
);

enum NavigationRole { main, source }

class RoleNavigationShell extends StatelessWidget {
  const RoleNavigationShell({
    required this.role,
    required this.index,
    required this.onDestination,
    required this.child,
    super.key,
  }) : assert(index >= 0 && index < 3);
  final NavigationRole role;
  final int index;
  final ValueChanged<int> onDestination;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final destinations = role == NavigationRole.main
        ? [
            ('Gelen Kutusu', 'Inbox', Icons.inbox_outlined),
            ('Cihazlar', 'Devices', Icons.devices_outlined),
            ('Ayarlar', 'Settings', Icons.settings_outlined),
          ]
        : [
            ('Durum', 'Status', Icons.shield_outlined),
            ('Gizlilik', 'Privacy', Icons.visibility_off_outlined),
            ('Ayarlar', 'Settings', Icons.settings_outlined),
          ];
    return Scaffold(
      body: child,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var destination = 0; destination < 3; destination++)
              Expanded(
                child: Semantics(
                  selected: destination == index,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      backgroundColor: destination == index
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                    onPressed: () => onDestination(destination),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(destinations[destination].$3),
                        const SizedBox(height: 4),
                        Text(
                          approvedText(
                            context,
                            destinations[destination].$1,
                            destinations[destination].$2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
