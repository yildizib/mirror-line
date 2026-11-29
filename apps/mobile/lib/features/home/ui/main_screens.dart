import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum MainEventType { call, sms, app }

enum FeedPresentation { loading, populated, empty, cached, failed }

enum PageBoundary { loading, retry, end, more }

enum MessageDelivery { sending, queued, sent, failed, expired }

enum CallPresentation { ringing, answered, missed, ended, staleAction }

class MainEventPresentation {
  const MainEventPresentation({
    required this.id,
    required this.source,
    required this.type,
    required this.title,
    required this.summary,
    required this.timestamp,
    this.hidden = false,
  });
  final String id;
  final String source;
  final MainEventType type;
  final String title;
  final String summary;
  final DateTime timestamp;
  final bool hidden;
}

class SourceBadge extends StatelessWidget {
  const SourceBadge(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    label: name,
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(name, overflow: TextOverflow.ellipsis, maxLines: 1),
      ),
    ),
  );
}

class EventRow extends StatelessWidget {
  const EventRow({required this.event, required this.onOpen, super.key});
  final MainEventPresentation event;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ApprovedRow(
    title: event.title,
    icon: switch (event.type) {
      MainEventType.call => Icons.call_outlined,
      MainEventType.sms => Icons.sms_outlined,
      MainEventType.app => Icons.apps,
    },
    description: event.hidden
        ? approvedText(context, 'İçerik gizlendi', 'Content hidden')
        : event.summary,
    status: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SourceBadge(event.source),
        const SizedBox(height: 8),
        Text(localActivityTime(context, event.timestamp)),
      ],
    ),
    action: approvedText(context, 'Ayrıntıları gör', 'View details'),
    onAction: onOpen,
  );
}

class FeedFilterBar extends StatelessWidget {
  const FeedFilterBar({
    required this.type,
    required this.source,
    required this.sources,
    required this.onType,
    required this.onSource,
    super.key,
  });
  final MainEventType? type;
  final String? source;
  final List<String> sources;
  final ValueChanged<MainEventType?> onType;
  final ValueChanged<String?> onSource;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in <MainEventType?, String>{
              null: approvedText(context, 'Tümü', 'All'),
              MainEventType.call: approvedText(context, 'Aramalar', 'Calls'),
              MainEventType.sms: 'SMS',
              MainEventType.app: approvedText(context, 'Uygulamalar', 'Apps'),
            }.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: type == entry.key,
                  onSelected: (_) => onType(entry.key),
                ),
              ),
          ],
        ),
      ),
      TextButton.icon(
        icon: const Icon(Icons.filter_list),
        label: Text(
          source ?? approvedText(context, 'Tüm Kaynaklar', 'All Sources'),
        ),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (sheetContext) => DraggableScrollableSheet(
            expand: false,
            builder: (_, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.all(20),
              children: [
                for (final value in <String?>[null, ...sources])
                  ListTile(
                    title: Text(
                      value ??
                          approvedText(context, 'Tüm Kaynaklar', 'All Sources'),
                    ),
                    selected: value == source,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onSource(value);
                    },
                  ),
                if (sources.isEmpty)
                  Text(
                    approvedText(
                      context,
                      'Henüz Kaynak Telefon yok.',
                      'No Source Phones yet.',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (type != null || source != null)
        TextButton(
          onPressed: () {
            onType(null);
            onSource(null);
          },
          child: Text(
            approvedText(context, 'Filtreleri temizle', 'Reset filters'),
          ),
        ),
    ],
  );
}

class PaginationBoundary extends StatelessWidget {
  const PaginationBoundary({
    required this.state,
    required this.onLoad,
    this.older = false,
    super.key,
  });
  final PageBoundary state;
  final VoidCallback onLoad;
  final bool older;

  @override
  Widget build(BuildContext context) => switch (state) {
    PageBoundary.loading => const ApprovedSkeleton(
      shape: SkeletonShape.conversation,
    ),
    PageBoundary.retry => RecoveryNotice(
      message: approvedText(
        context,
        'Diğer etkinlikler yüklenemedi.',
        'Couldn’t load more activity.',
      ),
      action: approvedText(context, 'Yeniden dene', 'Retry'),
      onAction: onLoad,
    ),
    PageBoundary.end => Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        older
            ? approvedText(
                context,
                'Konuşmanın başlangıcı',
                'Beginning of conversation',
              )
            : approvedText(context, 'Listenin sonu', 'End of list'),
      ),
    ),
    PageBoundary.more => TextButton(
      onPressed: onLoad,
      child: Text(
        older
            ? approvedText(
                context,
                'Önceki mesajları yükle',
                'Load older messages',
              )
            : approvedText(context, 'Daha fazla yükle', 'Load more'),
      ),
    ),
  };
}

class MainInboxScreen extends StatelessWidget {
  const MainInboxScreen({
    required this.state,
    required this.events,
    required this.boundary,
    required this.sources,
    required this.onOpen,
    required this.onRetry,
    required this.onLoadMore,
    required this.onType,
    required this.onSource,
    required this.onAddSource,
    this.type,
    this.source,
    super.key,
  });
  final FeedPresentation state;
  final List<MainEventPresentation> events;
  final PageBoundary boundary;
  final List<String> sources;
  final MainEventType? type;
  final String? source;
  final ValueChanged<MainEventPresentation> onOpen;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final VoidCallback onAddSource;
  final ValueChanged<MainEventType?> onType;
  final ValueChanged<String?> onSource;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Gelen Kutusu', 'Inbox'),
    children: [
      FeedFilterBar(
        type: type,
        source: source,
        sources: sources,
        onType: onType,
        onSource: onSource,
      ),
      if (state == FeedPresentation.loading && events.isEmpty)
        const ApprovedSkeleton()
      else ...[
        if (state == FeedPresentation.cached)
          RecoveryNotice(
            message: approvedText(
              context,
              'Güncel veriye ulaşılamadı. Daha önce yüklenen içerik gösteriliyor.',
              'Couldn’t reach current data. Showing previously loaded content.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == FeedPresentation.failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Etkinlikler yüklenemedi.',
              'Couldn’t load activity.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == FeedPresentation.empty) ...[
          Text(
            approvedText(context, 'Henüz etkinlik yok', 'No activity yet'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            approvedText(
              context,
              'Kaynak Telefonlarından gelen çağrı, SMS ve bildirimler burada görünecek.',
              'Calls, SMS, and notifications from your Source Phones will appear here.',
            ),
          ),
          if (sources.isEmpty)
            ApprovedAction(
              label: approvedText(
                context,
                'Kaynak Telefon ekle',
                'Add Source Phone',
              ),
              onPressed: onAddSource,
            ),
        ],
        for (final event in events)
          EventRow(event: event, onOpen: () => onOpen(event)),
        if (events.isNotEmpty)
          PaginationBoundary(state: boundary, onLoad: onLoadMore),
      ],
    ],
  );
}

class CallDetailScreen extends StatelessWidget {
  const CallDetailScreen({
    required this.source,
    required this.identity,
    required this.timestamp,
    required this.duration,
    required this.state,
    required this.canReject,
    required this.onReject,
    this.processing = false,
    super.key,
  });
  final String source;
  final String identity;
  final DateTime timestamp;
  final Duration duration;
  final CallPresentation state;
  final bool canReject;
  final VoidCallback onReject;
  final bool processing;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      CallPresentation.ringing => ('Çalıyor', 'Ringing'),
      CallPresentation.answered => ('Yanıtlandı', 'Answered'),
      CallPresentation.missed => ('Cevapsız', 'Missed'),
      CallPresentation.ended => ('Sona erdi', 'Ended'),
      CallPresentation.staleAction => (
        'Bu işlem artık kullanılamıyor.',
        'This action is no longer available.',
      ),
    };
    return ApprovedPage(
      title: approvedText(context, 'Arama ayrıntısı', 'Call detail'),
      children: [
        SourceBadge(source),
        const SizedBox(height: 16),
        Text(identity, style: Theme.of(context).textTheme.titleLarge),
        Text(localActivityTime(context, timestamp)),
        Text(
          approvedText(
            context,
            'Süre: ${duration.inSeconds} saniye',
            'Duration: ${duration.inSeconds} seconds',
          ),
        ),
        const SizedBox(height: 16),
        Text(approvedText(context, tr, en)),
        if (state == CallPresentation.ringing && canReject)
          ApprovedAction(
            label: approvedText(context, 'Aramayı reddet', 'Reject call'),
            onPressed: onReject,
            busy: processing,
          ),
      ],
    );
  }
}

class SmsThreadsScreen extends StatelessWidget {
  const SmsThreadsScreen({
    required this.state,
    required this.threads,
    required this.onOpen,
    required this.onRetry,
    super.key,
  });
  final FeedPresentation state;
  final List<MainEventPresentation> threads;
  final ValueChanged<MainEventPresentation> onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'SMS konuşmaları', 'SMS conversations'),
    children: [
      if (state == FeedPresentation.loading)
        const ApprovedSkeleton()
      else ...[
        if (state == FeedPresentation.failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Konuşmalar yüklenemedi.',
              'Couldn’t load conversations.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == FeedPresentation.empty)
          Text(approvedText(context, 'Henüz mesaj yok.', 'No messages yet.')),
        for (final thread in threads)
          EventRow(event: thread, onOpen: () => onOpen(thread)),
      ],
    ],
  );
}

class MessagePresentation {
  const MessagePresentation({
    required this.id,
    required this.text,
    required this.timestamp,
    required this.outgoing,
    required this.delivery,
  });
  final String id;
  final String text;
  final DateTime timestamp;
  final bool outgoing;
  final MessageDelivery delivery;
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    required this.onRetry,
    required this.onExplain,
    super.key,
  });
  final MessagePresentation message;
  final VoidCallback onRetry;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (message.delivery) {
      MessageDelivery.sending => ('Gönderiliyor', 'Sending'),
      MessageDelivery.queued => ('Sırada', 'Queued'),
      MessageDelivery.sent => ('Gönderildi', 'Sent'),
      MessageDelivery.failed => ('Gönderilemedi', 'Failed'),
      MessageDelivery.expired => ('Süresi doldu', 'Expired'),
    };
    return Align(
      alignment: message.outgoing
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .9,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: message.outgoing
                ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message.text),
              const SizedBox(height: 8),
              Text(localActivityTime(context, message.timestamp)),
              if (message.outgoing) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(approvedText(context, tr, en)),
                ),
                if (message.delivery == MessageDelivery.failed)
                  TextButton(
                    onPressed: onRetry,
                    child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
                  ),
                if (message.delivery == MessageDelivery.expired)
                  TextButton(
                    onPressed: onExplain,
                    child: Text(
                      approvedText(
                        context,
                        'Neden süresi doldu?',
                        'Why did it expire?',
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NewMessagesChip extends StatelessWidget {
  const NewMessagesChip({
    required this.count,
    required this.onLatest,
    super.key,
  });
  final int count;
  final VoidCallback onLatest;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onLatest,
    child: Text(
      '${approvedText(context, 'Yeni mesajlar', 'New messages')} ($count)',
    ),
  );
}

/// Messages arrive oldest-first. Older-page insertions keep the viewport
/// anchored; live arrivals do not move someone reading history.
class SmsConversationScreen extends StatefulWidget {
  const SmsConversationScreen({
    required this.source,
    required this.identity,
    required this.messages,
    required this.boundary,
    required this.onOlder,
    required this.onSend,
    required this.onRetryMessage,
    required this.onExplainExpired,
    this.sendAvailable = true,
    this.sending = false,
    super.key,
  });
  final String source;
  final String identity;
  final List<MessagePresentation> messages;
  final PageBoundary boundary;
  final VoidCallback onOlder;
  final ValueChanged<String> onSend;
  final ValueChanged<String> onRetryMessage;
  final ValueChanged<String> onExplainExpired;
  final bool sendAvailable;
  final bool sending;

  @override
  State<SmsConversationScreen> createState() => _SmsConversationScreenState();
}

class _SmsConversationScreenState extends State<SmsConversationScreen> {
  final _scroll = ScrollController();
  final _composer = TextEditingController();
  int _unread = 0;

  @override
  void didUpdateWidget(SmsConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.identity != widget.identity) {
      _composer.clear();
      _unread = 0;
      return;
    }
    if (!_scroll.hasClients ||
        oldWidget.messages.isEmpty ||
        widget.messages.isEmpty) {
      return;
    }
    final previousMax = _scroll.position.maxScrollExtent;
    final previousOffset = _scroll.offset;
    final readingHistory = previousMax - previousOffset > 80;
    final oldFirst = oldWidget.messages.first.id;
    final oldLast = oldWidget.messages.last.id;
    final prependCount = widget.messages.indexWhere(
      (message) => message.id == oldFirst,
    );
    final oldLastIndex = widget.messages.indexWhere(
      (message) => message.id == oldLast,
    );
    final appended = oldLastIndex < 0
        ? 0
        : widget.messages.length - oldLastIndex - 1;
    if (readingHistory) _unread += appended;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (prependCount > 0 && appended == 0) {
        _scroll.jumpTo(
          (previousOffset + _scroll.position.maxScrollExtent - previousMax)
              .clamp(0, _scroll.position.maxScrollExtent),
        );
      } else if (appended > 0 && !readingHistory) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _composer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.identity,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                SourceBadge(widget.source),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                PaginationBoundary(
                  state: widget.boundary,
                  onLoad: widget.onOlder,
                  older: true,
                ),
                for (final message in widget.messages)
                  MessageBubble(
                    key: ValueKey(message.id),
                    message: message,
                    onRetry: () => widget.onRetryMessage(message.id),
                    onExplain: () => widget.onExplainExpired(message.id),
                  ),
              ],
            ),
          ),
          if (_unread > 0)
            NewMessagesChip(
              count: _unread,
              onLatest: () {
                _scroll.jumpTo(_scroll.position.maxScrollExtent);
                setState(() => _unread = 0);
              },
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _composer,
                    minLines: 1,
                    maxLines: 3,
                    enabled: widget.sendAvailable && !widget.sending,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: approvedText(context, 'Mesaj', 'Message'),
                      helperText: widget.sendAvailable
                          ? null
                          : approvedText(
                              context,
                              'Yanıt şu anda kullanılamıyor.',
                              'Reply is currently unavailable.',
                            ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: approvedText(context, 'Gönder', 'Send'),
                  onPressed:
                      !widget.sendAvailable ||
                          widget.sending ||
                          _composer.text.trim().isEmpty
                      ? null
                      : () => widget.onSend(_composer.text.trim()),
                  icon: const Icon(Icons.send_outlined),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

enum NotificationDetailPresentation { replySupported, viewOnly, hidden }

class AppNotificationDetailScreen extends StatefulWidget {
  const AppNotificationDetailScreen({
    required this.event,
    required this.state,
    required this.onReply,
    this.sending = false,
    this.failed = false,
    super.key,
  });
  final MainEventPresentation event;
  final NotificationDetailPresentation state;
  final ValueChanged<String> onReply;
  final bool sending;
  final bool failed;

  @override
  State<AppNotificationDetailScreen> createState() =>
      _AppNotificationDetailScreenState();
}

class _AppNotificationDetailScreenState
    extends State<AppNotificationDetailScreen> {
  final _reply = TextEditingController();
  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: widget.event.title,
    children: [
      SourceBadge(widget.event.source),
      const SizedBox(height: 16),
      Text(localActivityTime(context, widget.event.timestamp)),
      Text(
        widget.state == NotificationDetailPresentation.hidden ||
                widget.event.hidden
            ? approvedText(context, 'İçerik gizlendi', 'Content hidden')
            : widget.event.summary,
      ),
      if (widget.failed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Yanıt gönderilemedi.',
            'Couldn’t send reply.',
          ),
        ),
      if (widget.state == NotificationDetailPresentation.replySupported) ...[
        const SizedBox(height: 16),
        TextField(
          controller: _reply,
          enabled: !widget.sending,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: approvedText(context, 'Yanıt', 'Reply'),
          ),
        ),
        ApprovedAction(
          label: approvedText(context, 'Gönder', 'Send'),
          busy: widget.sending,
          onPressed: _reply.text.trim().isEmpty
              ? null
              : () => widget.onReply(_reply.text.trim()),
        ),
      ] else
        Text(approvedText(context, 'Yalnızca görüntüleme', 'View only')),
    ],
  );
}

class SourceDeviceDetailScreen extends StatelessWidget {
  const SourceDeviceDetailScreen({
    required this.name,
    required this.status,
    required this.features,
    required this.onRemove,
    this.lastActivity,
    super.key,
  });
  final String name;
  final ApprovedStatus status;
  final Map<String, ApprovedStatus> features;
  final DateTime? lastActivity;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: name,
    children: [
      FeatureStatusLabel(status),
      if (lastActivity != null) Text(localActivityTime(context, lastActivity!)),
      for (final entry in features.entries)
        ApprovedRow(
          title: entry.key,
          icon: Icons.checklist,
          status: FeatureStatusLabel(entry.value),
        ),
      TextButton(
        onPressed: onRemove,
        child: Text(
          approvedText(context, 'Bağlantıyı kaldır', 'Remove connection'),
        ),
      ),
    ],
  );
}

class RemoveSourceScreen extends StatelessWidget {
  const RemoveSourceScreen({
    required this.name,
    required this.onConfirm,
    required this.onCancel,
    this.processing = false,
    this.failed = false,
    super.key,
  });
  final String name;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool processing;
  final bool failed;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(
      context,
      'Kaynak bağlantısını kaldır?',
      'Remove Source connection?',
    ),
    children: [
      Text(name),
      Text(
        approvedText(
          context,
          'Bu Kaynaktan yeni etkinlik alınmayacak. Yeniden kullanmak için eşleştirmelisin.',
          'New activity from this Source will stop. Pair it again to use it.',
        ),
      ),
      if (failed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Bağlantı kaldırılamadı.',
            'Couldn’t remove the connection.',
          ),
        ),
      TextButton(
        onPressed: processing ? null : onCancel,
        child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
      ),
      ApprovedAction(
        label: approvedText(context, 'Bağlantıyı kaldır', 'Remove connection'),
        onPressed: onConfirm,
        busy: processing,
        destructive: true,
      ),
    ],
  );
}
