import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/ui/notification_event_detail_route.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_detail_provider.dart';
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
    testWidgets('$language type filters are selectable', (tester) async {
      late _Feed feed;
      final container = ProviderContainer(
        overrides: [
          homeFeedPaginatedProvider.overrideWith((ref) => feed = _Feed(ref)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: HomeFeedScreen()),
          ),
        ),
      );
      expect(find.text(language == 'en' ? 'All' : 'Tümü'), findsOneWidget);
      expect(
        find.text(language == 'en' ? 'Calls' : 'Aramalar'),
        findsOneWidget,
      );
      expect(find.text('SMS'), findsOneWidget);
      expect(
        find.text(language == 'en' ? 'Apps' : 'Uygulamalar'),
        findsOneWidget,
      );
      await tester.tap(find.text('SMS'));
      await tester.pump();
      feed.show(
        PaginatedListState(hasLoadedInitial: true, hasReachedEnd: true),
      );
      await tester.pump();
      expect(
        find.text(language == 'en' ? 'No saved SMS' : 'Kaydedilmiş SMS yok'),
        findsOneWidget,
      );
      expect(
        find.text(
          language == 'en'
              ? 'Activity saved on this phone'
              : 'Bu telefona kaydedilen etkinlikler',
        ),
        findsOneWidget,
      );
      expect(container.read(homeFeedFilterProvider), HomeFeedFilter.sms);
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'SMS'),
      );
      expect(chip.selected, isTrue);
      await tester.ensureVisible(
        find.text(language == 'en' ? 'Reset filter' : 'Filtreyi sıfırla'),
      );
      await tester.tap(
        find.text(language == 'en' ? 'Reset filter' : 'Filtreyi sıfırla'),
      );
      await tester.pump();
      expect(container.read(homeFeedFilterProvider), HomeFeedFilter.all);
    });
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
                HomeCallView(
                  id: 'call',
                  direction: 'incoming',
                  number: '+111',
                  contactName: 'Alice',
                  timestamp: date,
                  status: 'missed',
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
  for (final language in ['en', 'tr']) {
    testWidgets(
      '$language saved notification supports pagination and retry states',
      (tester) async {
        late _Feed feed;
        var opened = false;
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
              home: Scaffold(
                body: HomeFeedScreen(
                  onOpenNotificationCheck: () => opened = true,
                ),
              ),
            ),
          ),
        );
        final check = language == 'tr'
            ? 'Bildirimlerde yeni etkinlikleri kontrol et'
            : 'Check for new activity in Notifications';
        await tester.tap(find.text(check));
        expect(opened, isTrue);
        final date = DateTime.utc(2026);
        final item = NotificationFeedItem(
          HomeNotificationView(
            id: 'relay:test',
            packageName: 'example.app',
            appName: 'Selected App',
            title: 'Hello',
            text: 'World',
            timestamp: date,
          ),
        );
        feed.show(
          PaginatedListState(
            items: [item],
            hasLoadedInitial: true,
            isLoading: true,
          ),
        );
        await tester.pump();
        expect(find.text('Selected App'), findsOneWidget);
        expect(find.text('Hello: World'), findsOneWidget);
        expect(
          find.text(
            language == 'tr'
                ? 'Bu telefona kaydedilen etkinlikler'
                : 'Activity saved on this phone',
          ),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('ciphertext'), findsNothing);
        expect(find.text('private-native-id'), findsNothing);
        feed.show(
          PaginatedListState(
            items: [item],
            hasLoadedInitial: true,
            hasError: true,
          ),
        );
        await tester.pump();
        expect(find.text('Selected App'), findsOneWidget);
        expect(
          find.text(
            language == 'tr'
                ? 'Etkinlik güncellenemedi. Yüklenen etkinlikler gösteriliyor.'
                : 'Could not update activity. Showing loaded events.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(language == 'tr' ? 'Tekrar dene' : 'Retry'));
        expect(feed.retries, 1);
        feed.show(
          PaginatedListState(
            items: [item],
            hasLoadedInitial: true,
            hasReachedEnd: true,
          ),
        );
        await tester.pump();
        expect(
          find.text(
            language == 'tr'
                ? 'Kaydedilen etkinliklerin sonu'
                : 'End of saved activity',
          ),
          findsOneWidget,
        );
      },
    );
  }
  for (final language in ['en', 'tr']) {
    testWidgets('$language Back returns from notification detail to Home', (
      tester,
    ) async {
      late _Feed feed;
      final date = DateTime(2025, 6, 3, 12, 30);
      final event = NotificationEvent(
        id: 'relay:event',
        nativeId: 'native-id',
        packageName: 'example.app',
        appName: 'Selected App',
        title: 'A title',
        text: 'A message',
        encrypted: 'ciphertext',
        timestamp: date,
        createdAt: date,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeFeedPaginatedProvider.overrideWith((ref) => feed = _Feed(ref)),
            notificationDetailProvider.overrideWith(
              (ref, id) async => id == event.id ? event : null,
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
      feed.show(
        PaginatedListState(
          items: [
            NotificationFeedItem(
              HomeNotificationView(
                id: event.id,
                packageName: event.packageName,
                appName: event.appName,
                title: event.title,
                text: event.text,
                timestamp: event.timestamp,
              ),
            ),
          ],
          hasLoadedInitial: true,
          hasReachedEnd: true,
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Selected App'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationEventDetailRoute), findsOneWidget);
      expect(find.text('A message'), findsOneWidget);
      await tester.tap(find.text(language == 'tr' ? 'Geri' : 'Back'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationEventDetailRoute), findsNothing);
      expect(find.byType(HomeFeedScreen), findsOneWidget);
      expect(find.text('Selected App'), findsOneWidget);
    });
  }
}
