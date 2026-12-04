import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/calls/ui/call_group_detail_screen.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/shared/presentation/message_presentation_extensions.dart';
import 'package:mirrorline/features/notifications/ui/notification_event_detail_route.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/shared/widgets/date_header.dart';
import 'package:mirrorline/shared/widgets/empty_state.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Default landing screen: SMS + Call + Notification events merged into
/// one read-only chronological stream (see homeFeedProvider). Tapping a
/// notification row opens its individual detail; delete/multi-select remains
/// in the per-type screens.
class HomeFeedScreen extends ConsumerWidget {
  const HomeFeedScreen({
    this.onOpenNotificationCheck,
    this.onOpenScopedSmsHistory,
    super.key,
  });
  final VoidCallback? onOpenNotificationCheck;
  final VoidCallback? onOpenScopedSmsHistory;

  Widget _withCheck(BuildContext context, Widget content) {
    if (onOpenNotificationCheck == null) return content;
    return Column(
      children: [
        TextButton(
          onPressed: onOpenNotificationCheck,
          child: Text(
            approvedText(
              context,
              'Bildirimlerde yeni etkinlikleri kontrol et',
              'Check for new activity in Notifications',
            ),
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(homeFeedFilterProvider);
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            approvedText(
              context,
              'Bu telefona kaydedilen etkinlikler',
              'Activity saved on this phone',
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in {
                HomeFeedFilter.all: approvedText(context, 'Tümü', 'All'),
                HomeFeedFilter.calls: approvedText(
                  context,
                  'Aramalar',
                  'Calls',
                ),
                HomeFeedFilter.sms: 'SMS',
                HomeFeedFilter.apps: approvedText(
                  context,
                  'Uygulamalar',
                  'Apps',
                ),
              }.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: filter == entry.key,
                    onSelected: (_) =>
                        ref.read(homeFeedFilterProvider.notifier).state =
                            entry.key,
                  ),
                ),
              if (filter != HomeFeedFilter.all)
                TextButton(
                  onPressed: () =>
                      ref.read(homeFeedFilterProvider.notifier).state =
                          HomeFeedFilter.all,
                  child: Text(
                    approvedText(context, 'Filtreyi sıfırla', 'Reset filter'),
                  ),
                ),
            ],
          ),
        ),
        if (filter == HomeFeedFilter.sms && onOpenScopedSmsHistory != null)
          TextButton(
            onPressed: onOpenScopedSmsHistory,
            child: Text(
              approvedText(context, 'Kaynak SMS geçmişi', 'Source SMS history'),
            ),
          ),
        Expanded(child: _content(context, ref)),
      ],
    );
  }

  Widget _content(BuildContext context, WidgetRef ref) {
    final feedState = ref.watch(homeFeedPaginatedProvider);
    final items = feedState.items;
    final l = AppLocalizations.of(context);

    if (items.isEmpty &&
        (feedState.isLoading ||
            (!feedState.hasLoadedInitial && !feedState.hasError))) {
      return _withCheck(
        context,
        Center(
          child: CircularProgressIndicator(semanticsLabel: l.stateLoading),
        ),
      );
    }
    if (items.isEmpty && feedState.hasError) {
      return _withCheck(
        context,
        Center(
          child: _FeedError(
            message: l.homeFeedLoadError,
            onRetry: ref.read(homeFeedPaginatedProvider.notifier).retry,
          ),
        ),
      );
    }
    if (items.isEmpty) {
      final filter = ref.watch(homeFeedFilterProvider);
      final message = switch (filter) {
        HomeFeedFilter.all => l.homeFeedEmpty,
        HomeFeedFilter.calls => approvedText(
          context,
          'Kaydedilmiş arama yok',
          'No saved calls',
        ),
        HomeFeedFilter.sms => approvedText(
          context,
          'Kaydedilmiş SMS yok',
          'No saved SMS',
        ),
        HomeFeedFilter.apps => approvedText(
          context,
          'Kaydedilmiş uygulama bildirimi yok',
          'No saved app notifications',
        ),
      };
      return _withCheck(
        context,
        EmptyState(icon: Icons.dashboard_outlined, message: message),
      );
    }

    // items are already sorted newest first by homeFeedProvider. Walk the
    // list and insert a DateHeader between rows whenever the calendar day
    // changes (same HR divider the per-type screens use).
    final children = <Widget>[];
    DateTime? previousDay;
    for (final item in items) {
      final ts = item.timestamp;
      final day = DateTime(ts.year, ts.month, ts.day);
      if (previousDay == null || day != previousDay) {
        if (previousDay != null) {
          children.add(const SizedBox(height: AppSpacing.sm));
        }
        children.add(DateHeader(date: day));
        previousDay = day;
      }
      children.add(const SizedBox(height: AppSpacing.sm));
      children.add(_FeedTile(item: item));
    }
    if (feedState.hasError) {
      children.add(
        _FeedError(
          message: l.homeFeedUpdateError,
          onRetry: ref.read(homeFeedPaginatedProvider.notifier).retry,
        ),
      );
    } else if (feedState.isLoading) {
      children.add(const SizedBox(height: AppSpacing.md));
      children.add(
        Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: l.stateLoading,
            ),
          ),
        ),
      );
    } else if (feedState.hasReachedEnd) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: Text(
                approvedText(
                  context,
                  'Kaydedilen etkinliklerin sonu',
                  'End of saved activity',
                ),
              ),
            ),
          ),
        ),
      );
    }

    return _withCheck(
      context,
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollEndNotification &&
              !feedState.isLoading &&
              !feedState.hasError &&
              !feedState.hasReachedEnd) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 500) {
              ref.read(homeFeedPaginatedProvider.notifier).loadMore();
            }
          }
          return false;
        },
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: children,
        ),
      ),
    );
  }
}

class _FeedError extends StatelessWidget {
  const _FeedError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(liveRegion: true, child: Text(message)),
      TextButton(
        onPressed: onRetry,
        child: Text(AppLocalizations.of(context).settingsRetry),
      ),
    ],
  );
}

class _FeedTile extends StatelessWidget {
  final HomeFeedItem item;

  const _FeedTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l = AppLocalizations.of(context);

    final IconData icon;
    final String title;
    final String subtitle;
    final DateTime timestamp;
    final VoidCallback onTap;

    switch (item) {
      case CallFeedItem(:final event):
        icon = event.direction == 'incoming'
            ? Icons.call_received_rounded
            : Icons.call_made_rounded;
        title = event.displayName(l);
        subtitle = event.statusLabel(l);
        timestamp = event.timestamp;
        onTap = () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CallGroupDetailScreen(groupKey: event.groupKey),
          ),
        );
      case SmsFeedItem(:final message):
        icon = message.direction == 'incoming'
            ? Icons.sms_rounded
            : Icons.send_rounded;
        title = message.displayName(l);
        subtitle = message.body;
        timestamp = message.timestamp;
        onTap = () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SmsThreadScreen(address: message.address),
          ),
        );
      case NotificationFeedItem(:final event):
        icon = Icons.notifications_rounded;
        title = event.displayName;
        subtitle = (event.title.isNotEmpty && event.title != event.appName)
            ? '${event.title}: ${event.text}'
            : event.text;
        timestamp = event.timestamp;
        onTap = () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NotificationEventDetailRoute(eventId: event.id),
          ),
        );
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: colorScheme.primaryContainer,
                child: Icon(icon, color: colorScheme.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                _formatTime(timestamp),
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final sameDay =
        time.year == now.year && time.month == now.month && time.day == now.day;
    if (sameDay) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    return '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}';
  }
}
