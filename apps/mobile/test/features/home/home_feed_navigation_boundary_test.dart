import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/ui/call_group_detail_screen.dart';
import 'package:mirrorline/features/calls/ui_service/call_group_provider.dart';
import 'package:mirrorline/features/home/ui/home_feed_screen.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/features/sms/ui_service/sms_connection_status_provider.dart';
import 'package:mirrorline/features/sms/ui_service/sms_thread_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class _Feed extends HomeFeedPaginated {
  _Feed(super.ref, HomeFeedItem item) {
    state = PaginatedListState(
      items: [item],
      hasLoadedInitial: true,
      hasReachedEnd: true,
    );
  }
}

class _SmsDetail extends SmsThreadDetailPaginated {
  _SmsDetail(super.ref, super.address, SmsPresentationMessage message) {
    state = PaginatedListState(
      items: [message],
      hasLoadedInitial: true,
      hasReachedEnd: true,
    );
  }
  @override
  Future<void> loadInitial() async {}
}

void main() {
  testWidgets('call feed row opens the corresponding caller group', (
    tester,
  ) async {
    final now = DateTime(2026);
    final call = CallPresentation(
      id: 'call-id',
      direction: 'incoming',
      number: '+111',
      contactName: 'Alice',
      timestamp: now,
      status: 'missed',
    );
    final view = HomeCallView(
      id: call.id,
      direction: call.direction,
      number: call.number,
      contactName: call.contactName,
      timestamp: now,
      status: call.status,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeFeedPaginatedProvider.overrideWith(
            (ref) => _Feed(ref, CallFeedItem(view)),
          ),
          callGroupsProvider.overrideWith(
            (ref) => [
              CallGroup(key: 'Alice', displayName: 'Alice', calls: [call]),
            ],
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: HomeFeedScreen()),
        ),
      ),
    );
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CallGroupDetailScreen>(find.byType(CallGroupDetailScreen))
          .groupKey,
      'Alice',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomeFeedScreen), findsOneWidget);
  });

  testWidgets('SMS feed row opens the matching address thread', (tester) async {
    final now = DateTime(2026);
    final view = HomeSmsView(
      id: 'sms-id',
      direction: 'incoming',
      address: '+222',
      contactName: 'Bob',
      body: 'hello',
      timestamp: now,
    );
    final message = SmsPresentationMessage(
      id: view.id,
      threadId: 'thread',
      address: view.address,
      contactName: view.contactName,
      body: view.body,
      direction: view.direction,
      status: 'received',
      timestamp: now,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeFeedPaginatedProvider.overrideWith(
            (ref) => _Feed(ref, SmsFeedItem(view)),
          ),
          smsThreadDetailPaginatedProvider.overrideWith(
            (ref, address) => _SmsDetail(ref, address, message),
          ),
          smsConnectionStatusProvider.overrideWithValue(false),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: HomeFeedScreen()),
        ),
      ),
    );
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SmsThreadScreen>(find.byType(SmsThreadScreen)).address,
      '+222',
    );
    expect(find.text('hello'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomeFeedScreen), findsOneWidget);
  });
}
