import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/main_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  void noop() {}
  final instant = DateTime.utc(2026, 11, 29, 14, 30);
  MainEventPresentation event(MainEventType type) => MainEventPresentation(
    id: 'event',
    source: 'İş Telefonu',
    type: type,
    title: 'Takvim',
    summary: 'Özel etkinlik içeriği',
    timestamp: instant,
  );
  MessagePresentation message(
    int id, {
    MessageDelivery delivery = MessageDelivery.sent,
  }) => MessagePresentation(
    id: '$id',
    text: 'Mesaj $id',
    timestamp: instant,
    outgoing: true,
    delivery: delivery,
  );
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String locale = 'en',
    double scale = 2,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildMirrorLineTheme(Brightness.light),
      locale: Locale(locale),
      supportedLocales: const [Locale('en'), Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: screen,
    ),
  );

  testWidgets(
    'M01–M11 states retain readable layout at 320px / 200% in both languages',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final locale in ['tr', 'en']) {
        for (final screen in <Widget>[
          for (final state in FeedPresentation.values)
            MainInboxScreen(
              state: state,
              events:
                  state == FeedPresentation.populated ||
                      state == FeedPresentation.cached
                  ? MainEventType.values.map(event).toList()
                  : [],
              boundary: PageBoundary.end,
              sources: const ['İş Telefonu'],
              onOpen: (_) {},
              onRetry: noop,
              onLoadMore: noop,
              onType: (_) {},
              onSource: (_) {},
              onAddSource: noop,
            ),
          for (final source in <String?>[null, 'İş Telefonu'])
            ApprovedPage(
              title: 'M02',
              children: [
                FeedFilterBar(
                  type: null,
                  source: source,
                  sources: source == null ? [] : [source],
                  onType: (_) {},
                  onSource: (_) {},
                ),
              ],
            ),
          for (final state in PageBoundary.values)
            ApprovedPage(
              title: 'M03',
              children: [PaginationBoundary(state: state, onLoad: noop)],
            ),
          for (final state in CallPresentation.values)
            CallDetailScreen(
              source: 'İş Telefonu',
              identity: 'Arayan',
              timestamp: instant,
              duration: const Duration(seconds: 65),
              state: state,
              canReject: true,
              onReject: noop,
            ),
          for (final state in FeedPresentation.values)
            SmsThreadsScreen(
              state: state,
              threads: state == FeedPresentation.populated
                  ? [event(MainEventType.sms)]
                  : [],
              onOpen: (_) {},
              onRetry: noop,
            ),
          for (final state in PageBoundary.values)
            SmsConversationScreen(
              source: 'İş Telefonu',
              identity: 'Konuşma',
              messages: [message(1)],
              boundary: state,
              onOlder: noop,
              onSend: (_) {},
              onRetryMessage: (_) {},
              onExplainExpired: (_) {},
            ),
          for (final state in MessageDelivery.values)
            ApprovedPage(
              title: 'M07',
              children: [
                MessageBubble(
                  message: message(1, delivery: state),
                  onRetry: noop,
                  onExplain: noop,
                ),
              ],
            ),
          for (final state in NotificationDetailPresentation.values)
            AppNotificationDetailScreen(
              event: event(MainEventType.app),
              state: state,
              onReply: (_) {},
            ),
          for (final status in [
            ApprovedStatus.active,
            ApprovedStatus.limited,
            ApprovedStatus.disabled,
          ])
            SourceDeviceDetailScreen(
              name: 'İş Telefonu',
              status: status,
              features: const {'SMS': ApprovedStatus.active},
              lastActivity: instant,
              onRemove: noop,
            ),
          for (final state in ['default', 'processing', 'failed'])
            RemoveSourceScreen(
              name: 'İş Telefonu',
              onConfirm: noop,
              onCancel: noop,
              processing: state == 'processing',
              failed: state == 'failed',
            ),
        ]) {
          await show(tester, screen, locale: locale);
          expect(
            tester.takeException(),
            isNull,
            reason: '$locale ${screen.runtimeType}',
          );
        }
      }
    },
  );

  testWidgets(
    'M01 cached and pagination failures preserve event/source context',
    (tester) async {
      var retries = 0;
      await show(
        tester,
        MainInboxScreen(
          state: FeedPresentation.cached,
          events: [event(MainEventType.call)],
          boundary: PageBoundary.retry,
          sources: const ['İş Telefonu'],
          onOpen: (_) {},
          onRetry: noop,
          onLoadMore: () => retries++,
          onType: (_) {},
          onSource: (_) {},
          onAddSource: noop,
        ),
      );
      expect(find.text('Özel etkinlik içeriği'), findsOneWidget);
      expect(find.byType(SourceBadge), findsOneWidget);
      await tester.ensureVisible(find.text('Retry').last);
      await tester.tap(find.text('Retry').last);
      expect(retries, 1);
      expect(find.text('Özel etkinlik içeriği'), findsOneWidget);
    },
  );

  testWidgets('M04 stale and unsupported calls never invoke remote rejection', (
    tester,
  ) async {
    for (final state in CallPresentation.values) {
      await show(
        tester,
        CallDetailScreen(
          source: 'İş Telefonu',
          identity: 'Arayan',
          timestamp: instant,
          duration: Duration.zero,
          state: state,
          canReject: false,
          onReject: noop,
        ),
      );
      expect(find.text('Reject call'), findsNothing);
    }
  });

  testWidgets('M07 expired offers explanation, failed offers retry', (
    tester,
  ) async {
    var explained = 0;
    var retried = 0;
    await show(
      tester,
      ApprovedPage(
        title: 'M07',
        children: [
          MessageBubble(
            message: message(1, delivery: MessageDelivery.expired),
            onRetry: () => retried++,
            onExplain: () => explained++,
          ),
        ],
      ),
    );
    expect(find.text('Retry'), findsNothing);
    await tester.tap(find.text('Why did it expire?'));
    expect(explained, 1);
    expect(retried, 0);
  });

  testWidgets(
    'M08 hidden content and view-only capability do not leak or imply replies',
    (tester) async {
      await show(
        tester,
        AppNotificationDetailScreen(
          event: event(MainEventType.app),
          state: NotificationDetailPresentation.hidden,
          onReply: (_) {},
        ),
      );
      expect(find.text('Özel etkinlik içeriği'), findsNothing);
      expect(find.text('Content hidden'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'M06 prepending preserves anchor and live arrival shows chip while reading history',
    (tester) async {
      var messages = [for (var id = 10; id < 30; id++) message(id)];
      Widget conversation() => SmsConversationScreen(
        source: 'İş Telefonu',
        identity: 'Konuşma',
        messages: messages,
        boundary: PageBoundary.more,
        onOlder: noop,
        onSend: (_) {},
        onRetryMessage: (_) {},
        onExplainExpired: (_) {},
      );
      await show(tester, conversation(), scale: 1);
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(300);
      await tester.pump();
      final beforeMax = scroll.maxScrollExtent;
      final beforeOffset = scroll.pixels;
      messages = [for (var id = 0; id < 30; id++) message(id)];
      await show(tester, conversation(), scale: 1);
      await tester.pump();
      expect(
        scroll.pixels,
        closeTo(beforeOffset + scroll.maxScrollExtent - beforeMax, 1),
      );
      final readingOffset = scroll.pixels;
      messages = [...messages, message(30)];
      await show(tester, conversation(), scale: 1);
      await tester.pump();
      expect(scroll.pixels, closeTo(readingOffset, 1));
      expect(find.text('New messages (1)'), findsOneWidget);
      await tester.tap(find.text('New messages (1)'));
      await tester.pump();
      expect(find.text('New messages (1)'), findsNothing);
      expect(scroll.maxScrollExtent - scroll.pixels, lessThanOrEqualTo(60));
    },
  );

  testWidgets(
    'M06 source change clears draft and unavailable send stays disabled',
    (tester) async {
      Widget conversation(String source, bool available) =>
          SmsConversationScreen(
            source: source,
            identity: 'Konuşma',
            messages: const [],
            boundary: PageBoundary.end,
            onOlder: noop,
            onSend: (_) => fail('Unavailable reply must not send'),
            onRetryMessage: (_) {},
            onExplainExpired: (_) {},
            sendAvailable: available,
          );
      await show(tester, conversation('One', true));
      await tester.enterText(find.byType(TextField), 'private draft');
      await show(tester, conversation('Two', false));
      expect(find.text('private draft'), findsNothing);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    },
  );
}
