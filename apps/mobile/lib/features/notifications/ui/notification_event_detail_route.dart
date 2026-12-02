import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart'
    show localActivityTime;
import 'package:mirrorline/features/notifications/ui_service/notification_detail_provider.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Resolves the event by ID against the current account and device each time.
class NotificationEventDetailRoute extends ConsumerWidget {
  const NotificationEventDetailRoute({required this.eventId, super.key});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(notificationDetailProvider(eventId));
    void back() => Navigator.of(context).maybePop();
    final title = approvedText(
      context,
      'Uygulama bildirimi',
      'App notification',
    );
    return ApprovedPage(
      title: title,
      onBack: back,
      children: result.when(
        skipLoadingOnRefresh: false,
        skipLoadingOnReload: false,
        loading: () => [
          Semantics(
            liveRegion: true,
            label: approvedText(
              context,
              'Bildirim yükleniyor…',
              'Loading notification…',
            ),
            child: const Center(child: CircularProgressIndicator()),
          ),
        ],
        error: (_, _) => [
          RecoveryNotice(
            message: approvedText(
              context,
              'Bildirim yüklenemedi.',
              'Could not load notification.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: () => ref.invalidate(notificationDetailProvider(eventId)),
          ),
        ],
        data: (event) => event == null
            ? [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    approvedText(
                      context,
                      'Bu bildirim artık kullanılamıyor.',
                      'This notification is no longer available.',
                    ),
                  ),
                ),
              ]
            : [
                Semantics(
                  header: true,
                  child: Text(
                    event.appName.trim().isEmpty ||
                            event.appName.trim() == event.packageName
                        ? title
                        : event.appName.trim(),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 12),
                Text(localActivityTime(context, event.timestamp)),
                if (event.title.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    event.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
                if (event.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(event.text),
                ],
                const SizedBox(height: 20),
                Text(
                  approvedText(context, 'Yalnızca görüntüleme', 'View only'),
                ),
              ],
      ),
    );
  }
}
