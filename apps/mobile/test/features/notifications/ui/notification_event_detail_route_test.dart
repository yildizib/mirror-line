import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/ui/notification_event_detail_route.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_detail_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

NotificationEvent _event() => NotificationEvent(
  id: 'relay:private',
  nativeId: 'native-secret',
  packageName: 'hidden.package',
  appName: 'Example app',
  title: 'Title',
  text: 'Message',
  encrypted: 'ciphertext-secret',
  timestamp: DateTime(2025, 6, 3, 12, 30),
  createdAt: DateTime(2025, 6, 3),
);

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets('$language detail loading, retry, missing and view-only', (
      tester,
    ) async {
      final pending = Completer<NotificationEvent?>();
      var reads = 0;
      var mode = 'loading';
      final container = ProviderContainer(
        overrides: [
          notificationDetailProvider.overrideWith((ref, id) {
            reads++;
            expect(id, 'relay:private');
            if (mode == 'loading') return pending.future;
            if (mode == 'failed') throw StateError('private diagnostic');
            if (mode == 'missing') return Future.value(null);
            return Future.value(_event());
          }),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const NotificationEventDetailRoute(eventId: 'relay:private'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Message'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(_event());
      await tester.pumpAndSettle();
      expect(find.text('Example app'), findsOneWidget);
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(
        find.text(language == 'tr' ? 'Yalnızca görüntüleme' : 'View only'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('native-secret'), findsNothing);
      expect(find.text('ciphertext-secret'), findsNothing);
      expect(find.text('relay:private'), findsNothing);
      mode = 'failed';
      container.invalidate(notificationDetailProvider('relay:private'));
      await tester.pumpAndSettle();
      expect(find.text('Message'), findsNothing);
      expect(
        find.text(
          language == 'tr'
              ? 'Bildirim yüklenemedi.'
              : 'Could not load notification.',
        ),
        findsOneWidget,
      );
      expect(find.text('private diagnostic'), findsNothing);
      mode = 'missing';
      await tester.tap(find.text(language == 'tr' ? 'Yeniden dene' : 'Retry'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'tr'
              ? 'Bu bildirim artık kullanılamıyor.'
              : 'This notification is no longer available.',
        ),
        findsOneWidget,
      );
      expect(find.text('Message'), findsNothing);
      expect(reads, 3);
    });
  }
  testWidgets(
    'unresolved application label does not expose package identifier',
    (tester) async {
      final original = _event();
      final unresolved = NotificationEvent(
        id: original.id,
        nativeId: original.nativeId,
        packageName: original.packageName,
        appName: original.packageName,
        title: original.title,
        text: original.text,
        encrypted: original.encrypted,
        timestamp: original.timestamp,
        createdAt: original.createdAt,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationDetailProvider.overrideWith(
              (ref, id) async => unresolved,
            ),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const NotificationEventDetailRoute(eventId: 'relay:private'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('hidden.package'), findsNothing);
      expect(find.text('App notification'), findsWidgets);
    },
  );
}
