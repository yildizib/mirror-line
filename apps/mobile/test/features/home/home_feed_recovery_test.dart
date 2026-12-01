import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/home/ui/home_feed_screen.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

class _Feed extends HomeFeedPaginated {
  _Feed(super.ref);
  int retries = 0;
  int moreRequests = 0;
  void show(PaginatedListState<HomeFeedItem> value) => state = value;
  @override
  Future<void> retry() async {
    retries++;
  }

  @override
  Future<void> loadMore() async {
    moreRequests++;
  }
}

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets(
      '$language feed distinguishes failure, empty and retained rows',
      (tester) async {
        late _Feed feed;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeFeedPaginatedProvider.overrideWith(
                (ref) => feed = _Feed(ref),
              ),
            ],
            child: MaterialApp(
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: HomeFeedScreen()),
            ),
          ),
        );
        final initialError = language == 'en'
            ? 'Could not load activity.'
            : 'Etkinlik yüklenemedi.';
        final empty = language == 'en'
            ? 'No activity yet'
            : 'Henüz etkinlik yok';
        final retry = language == 'en' ? 'Retry' : 'Tekrar dene';
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text(empty), findsNothing);
        feed.show(PaginatedListState(hasError: true));
        await tester.pump();
        expect(find.text(initialError), findsOneWidget);
        expect(find.text(empty), findsNothing);
        final semantics = tester.getSemantics(find.text(initialError));
        expect(semantics.flagsCollection.isLiveRegion, isTrue);
        await tester.tap(find.text(retry));
        expect(feed.retries, 1);
        feed.show(
          PaginatedListState(hasLoadedInitial: true, hasReachedEnd: true),
        );
        await tester.pump();
        expect(find.text(empty), findsOneWidget);
        expect(find.text(initialError), findsNothing);
        final date = DateTime.utc(2020);
        feed.show(
          PaginatedListState(
            hasLoadedInitial: true,
            hasError: true,
            items: [
              CallFeedItem(
                CallEvent(
                  id: 'call',
                  direction: 'incoming',
                  number: '+111',
                  contactName: 'Alice',
                  timestamp: date,
                  encrypted: '',
                  status: 'missed',
                  createdAt: date,
                ),
              ),
            ],
          ),
        );
        await tester.pump();
        expect(find.text('Alice'), findsOneWidget);
        expect(
          find.text(
            language == 'en'
                ? 'Could not update activity. Showing loaded events.'
                : 'Etkinlik güncellenemedi. Yüklenen etkinlikler gösteriliyor.',
          ),
          findsOneWidget,
        );
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(feed.moreRequests, 0);
        await tester.tap(find.text(retry));
        expect(feed.retries, 2);
      },
    );
  }
}
