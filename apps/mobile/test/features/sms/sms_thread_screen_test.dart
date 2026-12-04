import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/ui/core/theme.dart';
import 'package:mirrorline/features/sms/ui/sms_screen.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_connection_status_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_actions_controller.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/features/sms/ui/widgets/sms_bubble.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class _FakeSmsThreadPaginated extends SmsThreadPaginated {
  _FakeSmsThreadPaginated(super.ref, List<SmsThread> threads) {
    state = PaginatedListState<SmsThread>(
      items: threads,
      hasLoadedInitial: true,
      hasReachedEnd: true,
    );
  }

  @override
  Future<void> loadInitial() async {}
}

class _FakeSmsThreadDetailPaginated extends SmsThreadDetailPaginated {
  _FakeSmsThreadDetailPaginated(super.ref, super.address);

  void complete(List<SmsPresentationMessage> messages) {
    state = PaginatedListState<SmsPresentationMessage>(
      items: messages,
      hasLoadedInitial: true,
      hasReachedEnd: true,
      pageOffset: messages.length,
    );
  }

  @override
  Future<void> loadInitial() async {}

  @override
  Future<void> refresh() async {}
}

class _TrackingSmsActions extends SmsActions {
  _TrackingSmsActions(super.ref, this.onReply);
  final void Function(String, String, String?, String?) onReply;
  @override
  bool get connected => true;
  @override
  Future<bool> reply(
    String address,
    String body, {
    String? contactName,
    String? threadId,
  }) async {
    onReply(address, body, contactName, threadId);
    return true;
  }
}

class _TrackingHistoryActions extends SmsHistoryActions {
  _TrackingHistoryActions(super.ref, this.onDelete);
  final void Function(List<String>) onDelete;
  @override
  Future<void> removeThreads(Iterable<String> addresses) async =>
      onDelete(addresses.toList());
}

class _TrackingNavigatorObserver extends NavigatorObserver {
  int popCount = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount++;
    super.didPop(route, previousRoute);
  }
}

void main() {
  final now = DateTime(2026, 8, 26, 12);
  final message = SmsPresentationMessage(
    id: 'message-1',
    threadId: 'thread-alice',
    address: '+111',
    contactName: 'Alice',
    body: 'Hello from Alice',
    direction: 'incoming',
    status: 'received',
    timestamp: now,
  );
  final thread = SmsThread(
    address: '+111',
    contactName: 'Alice',
    messages: [message],
    displayName: 'Alice',
  );

  List<Override> overrides({
    bool connected = false,
    void Function(String, String, String?, String?)? onReply,
  }) => [
    smsThreadsPaginatedProvider.overrideWith(
      (ref) => _FakeSmsThreadPaginated(ref, [thread]),
    ),
    smsThreadDetailPaginatedProvider.overrideWith((ref, address) {
      final notifier = _FakeSmsThreadDetailPaginated(ref, address);
      Future.microtask(
        () => notifier.complete(address == '+111' ? [message] : []),
      );
      return notifier;
    }),
    smsConnectionStatusProvider.overrideWithValue(connected),
    if (onReply != null)
      smsActionsProvider.overrideWith(
        (ref) => _TrackingSmsActions(ref, onReply),
      ),
  ];

  Widget buildApp(Widget home, {List<NavigatorObserver> observers = const []}) {
    return ProviderScope(
      overrides: overrides(),
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorObservers: observers,
        home: home,
      ),
    );
  }

  testWidgets('one tap keeps a populated SMS thread open', (tester) async {
    final observer = _TrackingNavigatorObserver();
    await tester.pumpWidget(buildApp(const SmsScreen(), observers: [observer]));

    expect(find.text('Alice'), findsOneWidget);
    observer.popCount = 0;
    await tester.tap(find.text('Alice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SmsThreadScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SmsThreadScreen),
        matching: find.text('Hello from Alice'),
      ),
      findsOneWidget,
    );
    expect(observer.popCount, 0);
  });

  testWidgets('confirmed empty SMS thread returns to its caller', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const SmsThreadScreen(address: '+empty'),
                ),
              ),
              child: const Text('Open empty thread'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open empty thread'));
    await tester.pumpAndSettle();

    expect(find.byType(SmsThreadScreen), findsNothing);
    expect(find.text('Open empty thread'), findsOneWidget);
  });
  testWidgets(
    'reply sends the presentation message contact and thread identity',
    (tester) async {
      (String, String, String?, String?)? sent;
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(
            connected: true,
            onReply: (address, body, contact, thread) =>
                sent = (address, body, contact, thread),
          ),
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SmsThreadScreen(address: '+111'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'hello back');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(sent, ('+111', 'hello back', 'Alice', 'thread-alice'));
    },
  );
  testWidgets('outgoing bubbles show localized delivery states', (
    tester,
  ) async {
    for (final status in ['pending', 'sent', 'delivered', 'failed', 'custom']) {
      final outgoing = SmsPresentationMessage(
        id: 'out',
        threadId: '',
        address: '+111',
        contactName: 'Alice',
        body: 'reply',
        direction: 'outgoing',
        status: status,
        timestamp: now,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SmsBubble(message: outgoing)),
        ),
      );
      expect(find.text('reply'), findsOneWidget);
      expect(find.textContaining('12:00 ·'), findsOneWidget);
    }
  });
  testWidgets('selected thread deletion reaches the UI service', (
    tester,
  ) async {
    List<String>? deleted;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides(),
          smsHistoryActionsProvider.overrideWith(
            (ref) => _TrackingHistoryActions(
              ref,
              (addresses) => deleted = addresses,
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SmsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.checklist_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_rounded));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AlertDialog));
    await tester.tap(find.text(AppLocalizations.of(context).commonDelete));
    await tester.pumpAndSettle();
    expect(deleted, ['+111']);
  });
}
