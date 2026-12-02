import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart'
    show smsThreadDetailPaginatedProvider;
import 'package:mirrorline/features/sms/ui_service/sms_connection_status_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_actions_controller.dart';
import 'package:mirrorline/features/sms/ui/widgets/sms_bubble.dart';
import 'package:mirrorline/shared/widgets/date_grouped_list.dart';

/// Full conversation with one address: every message exchanged with them,
/// oldest first, chat-bubble style, with the reply composer inline at the
/// bottom -- makes it visually obvious a reply belongs to this thread,
/// unlike the old flat global list + popup dialog.
class SmsThreadScreen extends ConsumerStatefulWidget {
  final String address;

  const SmsThreadScreen({required this.address, super.key});

  @override
  ConsumerState<SmsThreadScreen> createState() => _SmsThreadScreenState();
}

class _SmsThreadScreenState extends ConsumerState<SmsThreadScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottom(animate: false),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (animate) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _send(SmsMessage lastMessage) async {
    final actions = ref.read(smsActionsProvider);
    if (!actions.connected) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    await actions.reply(
      widget.address,
      text,
      contactName: lastMessage.contactName,
      threadId: lastMessage.threadId,
    );

    if (!mounted) return;
    _controller.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  Widget build(BuildContext context) {
    final connected = ref.watch(smsConnectionStatusProvider);
    final threadState = ref.watch(
      smsThreadDetailPaginatedProvider(widget.address),
    );
    final messages = threadState.items;

    if (messages.isEmpty &&
        threadState.hasLoadedInitial &&
        !threadState.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final latest = ref.read(
          smsThreadDetailPaginatedProvider(widget.address),
        );
        if (latest.hasLoadedInitial &&
            !latest.isLoading &&
            latest.items.isEmpty) {
          Navigator.maybePop(context);
        }
      });
      return const Scaffold(body: SizedBox.shrink());
    }

    if (messages.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.address)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final displayName = messages.reversed
        .map((m) => m.contactName)
        .firstWhere((name) => name.isNotEmpty, orElse: () => widget.address);

    return Scaffold(
      appBar: AppBar(title: Text(displayName)),
      body: Column(
        children: [
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollEndNotification &&
                    !threadState.isLoading &&
                    !threadState.hasReachedEnd) {
                  final metrics = notification.metrics;
                  if (metrics.pixels <= metrics.minScrollExtent + 500) {
                    ref
                        .read(
                          smsThreadDetailPaginatedProvider(
                            widget.address,
                          ).notifier,
                        )
                        .loadOlder();
                  }
                }
                return false;
              },
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  if (threadState.isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ...buildDateGroupedItems(
                    context: context,
                    items: messages,
                    timestampOf: (message) => message.timestamp,
                    itemBuilder: (context, message) =>
                        SmsBubble(message: message),
                  ),
                ],
              ),
            ),
          ),
          _ComposeBar(
            controller: _controller,
            onSend: () => _send(messages.last),
            enabled: connected,
          ),
        ],
      ),
    );
  }
}

class _ComposeBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final bool enabled;

  const _ComposeBar({
    required this.controller,
    required this.onSend,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: enabled ? (_) => onSend() : null,
                decoration: InputDecoration(
                  hintText: enabled ? l.smsReplyHint : l.connStatusDisconnected,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.filled(
              icon: const Icon(Icons.send_rounded),
              onPressed: enabled ? onSend : null,
              tooltip: enabled ? null : l.connStatusDisconnected,
            ),
          ],
        ),
      ),
    );
  }
}
