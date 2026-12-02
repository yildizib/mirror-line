import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';

import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/service/legacy_settings_service.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/settings/facade/local_storage_facade.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class _Account implements AccountController {
  int generation = 0;
  final controller = StreamController<int>.broadcast(sync: true);
  @override
  int get accountGeneration => generation;
  @override
  Stream<int> get accountTransitions => controller.stream;
  void switchAccount() {
    generation++;
    controller.add(generation);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetSync extends StateNotifier<bool> implements SyncFacade {
  _ResetSync(this.operations, {this.failAt}) : super(false);
  final List<String> operations;
  final String? failAt;
  @override
  Future<void> stopAll() async {
    operations.add('stop');
    if (failAt == 'stop') throw StateError('stop failed');
  }

  @override
  Future<void> clearQueue() async {
    operations.add('queue');
    if (failAt == 'queue') throw StateError('queue failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetCalls extends StateNotifier<List<CallEvent>> implements CallFacade {
  _ResetCalls(this.operations) : super([]);
  final List<String> operations;
  @override
  Future<void> removeAll() async {
    operations.add('calls');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetSms extends StateNotifier<List<SmsMessage>> implements SmsFacade {
  _ResetSms(this.operations) : super([]);
  final List<String> operations;
  @override
  Future<void> removeAll() async {
    operations.add('sms');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetNotifications extends StateNotifier<List<NotificationEvent>>
    implements NotificationFacade {
  _ResetNotifications(this.operations) : super([]);
  final List<String> operations;
  @override
  Future<void> removeAll() async {
    operations.add('notifications');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetPeer extends StateNotifier<Peer?> implements PeerFacade {
  _ResetPeer(this.operations) : super(null);
  final List<String> operations;
  @override
  Future<void> reset() async {
    operations.add('peer');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResetIdentity implements SettingsIdentityGateway {
  _ResetIdentity(this.operations);
  final List<String> operations;
  @override
  Future<void> clearAll() async {
    operations.add('identity');
  }
}

class _FakeHistory implements LocalHistoryFacade {
  int persistedDays = 30;
  int reads = 0;
  final selections = <int>[];
  int clears = 0;
  int count = 0;
  int countReads = 0;
  Future<int> Function()? read;
  Future<int> Function()? readCount;
  Future<void> Function(int)? select;
  Future<void> Function()? clearCallback;
  Future<void> Function()? resetCallback;

  @override
  Future<int> days() {
    reads++;
    return read?.call() ?? Future.value(persistedDays);
  }

  @override
  Future<int> recordCount() {
    countReads++;
    return readCount?.call() ?? Future.value(count);
  }

  @override
  Future<void> selectDays(int value) {
    selections.add(value);
    return select?.call(value) ?? Future.value();
  }

  @override
  Future<void> clear() {
    clears++;
    return clearCallback?.call() ?? Future.value();
  }

  @override
  Future<void> sweep() async {}

  @override
  Future<void> resetForDevice() async => resetCallback?.call();
}

class _FakeStorage extends LocalStorageFacade {
  int bytes = 4096;
  int reads = 0;
  Future<int> Function()? read;

  @override
  Future<int> getDatabaseStorageBytes() {
    reads++;
    return read?.call() ?? Future.value(bytes);
  }
}

Future<void> _open(
  WidgetTester tester,
  _FakeHistory history, {
  Locale locale = const Locale('en'),
  _FakeStorage? storage,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localHistoryFacadeProvider.overrideWithValue(history),
        localStorageFacadeProvider.overrideWithValue(storage ?? _FakeStorage()),
      ],
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('tr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const HistorySettingsRoute()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> _confirmClear(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Clear received notifications'));
  await tester.tap(find.text('Clear received notifications'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Clear'));
  await tester.pump();
}

void main() {
  for (final locale in ['en', 'tr']) {
    String summary(int count) => locale == 'en'
        ? 'Received notifications for this account and device: $count'
        : 'Bu hesap ve cihazda alınan bildirim: $count';
    final refresh = locale == 'en' ? 'Refresh summary' : 'Özeti yenile';
    final loading = locale == 'en'
        ? 'Loading received notification summary…'
        : 'Alınan bildirim özeti yükleniyor…';
    final failure = locale == 'en'
        ? 'Couldn’t load received notification count.'
        : 'Alınan bildirim sayısı yüklenemedi.';

    final size = locale == 'en'
        ? 'Size of local database files at last check: 4.0 KiB'
        : 'Son kontrolde yerel veritabanı dosyalarının boyutu: 4.0 KiB';
    final sizeRefresh = locale == 'en'
        ? 'Refresh database size'
        : 'Veritabanı boyutunu yenile';
    final sizeRetry = locale == 'en'
        ? 'Retry database size'
        : 'Veritabanı boyutunu yeniden dene';
    final sizeLoading = locale == 'en'
        ? 'Loading size of local database files…'
        : 'Yerel veritabanı dosyalarının boyutu yükleniyor…';
    final sizeFailure = locale == 'en'
        ? 'Couldn’t load size of local database files.'
        : 'Yerel veritabanı dosyalarının boyutu yüklenemedi.';

    testWidgets('$locale database size failure and retry are independent', (
      tester,
    ) async {
      final history = _FakeHistory()..count = 7;
      final storage = _FakeStorage()
        ..read = () => Future.error(StateError('size'));
      await _open(tester, history, locale: Locale(locale), storage: storage);
      expect(find.text(sizeFailure), findsOneWidget);
      expect(find.text(summary(7)), findsOneWidget);
      final historyReads = history.reads;
      final countReads = history.countReads;
      storage.read = null;
      await tester.ensureVisible(find.text(sizeRetry));
      await tester.tap(find.text(sizeRetry));
      await tester.pumpAndSettle();
      expect(find.text(size), findsOneWidget);
      expect(history.reads, historyReads);
      expect(history.countReads, countReads);
      expect(history.clears, 0);
    });

    testWidgets('$locale old size cannot replace post-clear result', (
      tester,
    ) async {
      final history = _FakeHistory()..count = 7;
      final storage = _FakeStorage();
      await _open(tester, history, locale: Locale(locale), storage: storage);
      expect(find.text(size), findsOneWidget);
      expect(
        find.text(
          locale == 'en'
              ? 'This covers local database files, not history alone or total app storage. Clearing history may not shrink these files immediately.'
              : 'Bu boyut yerel veritabanı dosyalarını kapsar; yalnızca geçmişi veya uygulamanın toplam depolama alanını göstermez. Geçmişi temizlemek dosyaları hemen küçültmeyebilir.',
        ),
        findsOneWidget,
      );
      final pending = Completer<int>();
      storage.read = () => pending.future;
      await tester.ensureVisible(find.text(sizeRefresh));
      await tester.tap(find.text(sizeRefresh));
      await tester.pump();
      expect(find.text(sizeLoading), findsOneWidget);
      expect(find.text(size), findsNothing);
      storage.read = () async => 8192;
      final clear = locale == 'en'
          ? 'Clear received notifications'
          : 'Alınan bildirimleri temizle';
      await tester.ensureVisible(find.text(clear));
      await tester.tap(find.text(clear));
      await tester.pumpAndSettle();
      await tester.tap(find.text(locale == 'en' ? 'Clear' : 'Temizle'));
      await tester.pumpAndSettle();
      final updated = locale == 'en'
          ? 'Size of local database files at last check: 8.0 KiB'
          : 'Son kontrolde yerel veritabanı dosyalarının boyutu: 8.0 KiB';
      expect(find.text(updated), findsOneWidget);
      expect(history.clears, 1);
      pending.complete(4096);
      await tester.pumpAndSettle();
      expect(find.text(updated), findsOneWidget);
      expect(find.text(size), findsNothing);
    });

    for (final initial in [0, 7]) {
      testWidgets('$locale summary shows $initial and refreshes read-only', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final history = _FakeHistory()..count = initial;
        await _open(tester, history, locale: Locale(locale));
        expect(find.text(summary(initial)), findsOneWidget);
        final reads = history.countReads;
        final retentionReads = history.reads;
        history.count = 12;
        await tester.ensureVisible(find.text(refresh));
        await tester.tap(find.text(refresh));
        await tester.pumpAndSettle();
        expect(find.text(summary(12)), findsOneWidget);
        await tester.ensureVisible(find.text(summary(12)));
        await tester.pumpAndSettle();
        expect(
          tester
              .getSemantics(find.text(summary(12)))
              .getSemanticsData()
              .flagsCollection
              .isLiveRegion,
          isTrue,
        );
        expect(history.countReads, greaterThan(reads));
        expect(history.reads, retentionReads);
        expect(history.selections, isEmpty);
        expect(history.clears, 0);
        semantics.dispose();
      });
    }

    testWidgets('$locale pending refresh hides stale count', (tester) async {
      final history = _FakeHistory()..count = 4;
      await _open(tester, history, locale: Locale(locale));
      expect(find.text(summary(4)), findsOneWidget);
      final pending = Completer<int>();
      history.readCount = () => pending.future;
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pump();
      expect(find.text(loading), findsOneWidget);
      expect(find.text(summary(4)), findsNothing);
      pending.complete(9);
      await tester.pumpAndSettle();
      expect(find.text(summary(9)), findsOneWidget);
      expect(history.selections, isEmpty);
      expect(history.clears, 0);
    });

    testWidgets('$locale count failure retries without blocking retention', (
      tester,
    ) async {
      final history = _FakeHistory()..count = 4;
      await _open(tester, history, locale: Locale(locale));
      expect(find.text(summary(4)), findsOneWidget);
      history.readCount = () => Future.error(StateError('count'));
      history.select = (value) async => history.persistedDays = value;
      final retentionReadsBeforeRefresh = history.reads;
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pumpAndSettle();
      expect(find.text(failure), findsOneWidget);
      expect(find.text(summary(4)), findsNothing);
      expect(history.reads, retentionReadsBeforeRefresh);
      await tester.ensureVisible(
        find.text(locale == 'en' ? '90 days' : '90 gün'),
      );
      await tester.tap(find.text(locale == 'en' ? '90 days' : '90 gün'));
      await tester.pumpAndSettle();
      expect(history.selections, [90]);
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(
                ChoiceChip,
                locale == 'en' ? '90 days' : '90 gün',
              ),
            )
            .selected,
        isTrue,
      );
      history.readCount = () async => 6;
      final reads = history.countReads;
      final retentionReads = history.reads;
      final retry = find.text(
        locale == 'en' ? 'Retry summary' : 'Özeti yeniden dene',
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text(summary(6)), findsOneWidget);
      expect(find.text(failure), findsNothing);
      expect(history.countReads, greaterThan(reads));
      expect(history.reads, retentionReads);
      expect(history.selections, [90]);
      expect(history.clears, 0);
    });

    testWidgets('$locale old count cannot replace post-mutation count', (
      tester,
    ) async {
      final history = _FakeHistory()..count = 4;
      await _open(tester, history, locale: Locale(locale));
      final pending = Completer<int>();
      history.readCount = () => pending.future;
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pump();
      expect(find.text(loading), findsOneWidget);
      history.readCount = () async => 2;
      history.select = (value) async => history.persistedDays = value;
      final retention = find.text(locale == 'en' ? '90 days' : '90 gün');
      await tester.ensureVisible(retention);
      await tester.tap(retention);
      await tester.pumpAndSettle();
      expect(find.text(summary(2)), findsOneWidget);
      pending.complete(4);
      await tester.pumpAndSettle();
      expect(find.text(summary(2)), findsOneWidget);
      expect(find.text(summary(4)), findsNothing);
      expect(history.selections, [90]);
    });

    testWidgets('$locale summary rereads after retention and clear', (
      tester,
    ) async {
      final history = _FakeHistory()..count = 10;
      history.select = (value) async {
        history.persistedDays = value;
        history.count = 5;
      };
      history.clearCallback = () async => history.count = 0;
      await _open(tester, history, locale: Locale(locale));
      expect(find.text(summary(10)), findsOneWidget);
      await tester.ensureVisible(
        find.text(locale == 'en' ? '90 days' : '90 gün'),
      );
      await tester.tap(find.text(locale == 'en' ? '90 days' : '90 gün'));
      await tester.pumpAndSettle();
      expect(find.text(summary(5)), findsOneWidget);
      final clear = find.text(
        locale == 'en'
            ? 'Clear received notifications'
            : 'Alınan bildirimleri temizle',
      );
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text(locale == 'en' ? 'Clear' : 'Temizle'));
      await tester.pumpAndSettle();
      expect(find.text(summary(0)), findsOneWidget);
      expect(history.selections, [90]);
      expect(history.clears, 1);
    });

    testWidgets('$locale initial read failure retries without mutation', (
      tester,
    ) async {
      final history = _FakeHistory();
      history.read = () => history.reads == 1
          ? Future.error(StateError('read'))
          : Future.value(30);
      await _open(tester, history, locale: Locale(locale));
      expect(
        find.text(
          locale == 'en'
              ? 'Couldn’t load history settings.'
              : 'Geçmiş ayarları yüklenemedi.',
        ),
        findsOneWidget,
      );
      expect(find.text(summary(0)), findsOneWidget);
      final countReads = history.countReads;
      await tester.ensureVisible(
        find.text(locale == 'en' ? 'Retry' : 'Yeniden dene'),
      );
      await tester.tap(find.text(locale == 'en' ? 'Retry' : 'Yeniden dene'));
      await tester.pumpAndSettle();
      expect(history.reads, 2);
      expect(history.countReads, greaterThan(countReads));
      expect(history.selections, isEmpty);
      expect(history.clears, 0);
      expect(find.text(locale == 'en' ? '30 days' : '30 gün'), findsOneWidget);
    });

    testWidgets('$locale independent recovery when both reads fail', (
      tester,
    ) async {
      final history = _FakeHistory();
      history.read = () => Future.error(StateError('retention'));
      history.readCount = () => Future.error(StateError('count'));
      await _open(tester, history, locale: Locale(locale));
      final retentionFailure = find.text(
        locale == 'en'
            ? 'Couldn’t load history settings.'
            : 'Geçmiş ayarları yüklenemedi.',
      );
      expect(retentionFailure, findsOneWidget);
      expect(find.text(failure), findsOneWidget);
      history.readCount = () async => 8;
      final retentionReads = history.reads;
      final countReads = history.countReads;
      final summaryRetry = find.text(
        locale == 'en' ? 'Retry summary' : 'Özeti yeniden dene',
      );
      await tester.ensureVisible(summaryRetry);
      await tester.tap(summaryRetry);
      await tester.pumpAndSettle();
      expect(find.text(summary(8)), findsOneWidget);
      expect(retentionFailure, findsOneWidget);
      expect(history.reads, retentionReads);
      expect(history.countReads, greaterThan(countReads));
      history.read = () async => 30;
      final countReadsBeforeRetentionRetry = history.countReads;
      final retentionRetry = find.text(
        locale == 'en' ? 'Retry' : 'Yeniden dene',
      );
      await tester.ensureVisible(retentionRetry);
      await tester.tap(retentionRetry);
      await tester.pumpAndSettle();
      expect(find.text(locale == 'en' ? '30 days' : '30 gün'), findsOneWidget);
      expect(find.text(summary(8)), findsOneWidget);
      expect(history.reads, retentionReads + 1);
      expect(history.countReads, greaterThan(countReadsBeforeRetentionRetry));
      expect(history.selections, isEmpty);
      expect(history.clears, 0);
    });

    testWidgets('$locale count renders while retention read is pending', (
      tester,
    ) async {
      final pending = Completer<int>();
      final history = _FakeHistory()
        ..count = 11
        ..read = () => pending.future;
      await _open(tester, history, locale: Locale(locale));
      expect(find.text(summary(11)), findsOneWidget);
      expect(history.countReads, greaterThan(0));
      expect(find.byType(ChoiceChip), findsNothing);
      final retentionReads = history.reads;
      history.count = 13;
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pumpAndSettle();
      expect(find.text(summary(13)), findsOneWidget);
      expect(history.reads, retentionReads);
      pending.complete(30);
      await tester.pumpAndSettle();
      expect(find.text(locale == 'en' ? '30 days' : '30 gün'), findsOneWidget);
      expect(find.text(summary(13)), findsOneWidget);
      expect(history.selections, isEmpty);
      expect(history.clears, 0);
    });

    testWidgets('$locale mutation failures have distinct messages', (
      tester,
    ) async {
      final history = _FakeHistory();
      history.select = (_) async => throw StateError('select');
      history.clearCallback = () async => throw StateError('clear');
      await _open(tester, history, locale: Locale(locale));
      await tester.ensureVisible(
        find.text(locale == 'en' ? '90 days' : '90 gün'),
      );
      await tester.tap(find.text(locale == 'en' ? '90 days' : '90 gün'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en'
              ? 'Couldn’t confirm the retention change for this account and device.'
              : 'Bu hesap ve cihazın alınan bildirim saklama süresi doğrulanamadı.',
        ),
        findsOneWidget,
      );
      final clearLabel = locale == 'en'
          ? 'Clear received notifications'
          : 'Alınan bildirimleri temizle';
      await tester.ensureVisible(find.text(clearLabel));
      await tester.tap(find.text(clearLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(locale == 'en' ? 'Clear' : 'Temizle'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en'
              ? 'Couldn’t confirm received notifications were cleared for this account and device.'
              : 'Bu hesap ve cihazın alınan bildirimlerinin temizlendiği doğrulanamadı.',
        ),
        findsOneWidget,
      );
      expect(history.clears, 1);
    });
  }

  testWidgets('late count after Back cannot replace new visit summary', (
    tester,
  ) async {
    final pending = Completer<int>();
    final history = _FakeHistory()..readCount = () => pending.future;
    await _open(tester, history);
    expect(find.text('Loading received notification summary…'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    history.readCount = () async => 2;
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      find.text('Received notifications for this account and device: 2'),
      findsOneWidget,
    );
    pending.complete(9);
    await tester.pumpAndSettle();
    expect(
      find.text('Received notifications for this account and device: 2'),
      findsOneWidget,
    );
    expect(
      find.text('Received notifications for this account and device: 9'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending retention disables actions until authoritative read', (
    tester,
  ) async {
    final pending = Completer<void>();
    final history = _FakeHistory()..select = (_) => pending.future;
    await _open(tester, history);
    await tester.tap(find.text('90 days'));
    await tester.pump();
    for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
      expect(chip.onSelected, isNull);
    }
    final clear = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Clear received notifications'),
    );
    expect(clear.onPressed, isNull);
    expect(history.selections, [90]);
    history.persistedDays = 90;
    pending.complete();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '90 days'))
          .selected,
      isTrue,
    );
    expect(history.reads, 2);
  });

  testWidgets('cancel never clears; confirmation invokes only fake clear', (
    tester,
  ) async {
    final history = _FakeHistory();
    await _open(tester, history);
    await tester.ensureVisible(find.text('Clear received notifications'));
    await tester.tap(find.text('Clear received notifications'));
    await tester.pumpAndSettle();
    final staleConfirm = tester
        .widget<SecurityConfirmationDialog>(
          find.byType(SecurityConfirmationDialog),
        )
        .onConfirm;
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    staleConfirm();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(history.clears, 0);
    await _confirmClear(tester);
    await tester.pumpAndSettle();
    expect(history.clears, 1);
    expect(history.reads, 2);
  });

  testWidgets('retention failure rereads persisted value and identifies action', (
    tester,
  ) async {
    final history = _FakeHistory();
    history.select = (_) async {
      history.persistedDays = 90;
      throw StateError('mutation may have committed');
    };
    await _open(tester, history);
    await tester.tap(find.text('90 days'));
    await tester.pumpAndSettle();
    expect(history.reads, 2);
    expect(history.selections, [90]);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '90 days'))
          .selected,
      isTrue,
    );
    expect(
      find.text(
        'Couldn’t confirm the retention change for this account and device.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Couldn’t confirm received notifications were cleared for this account and device.',
      ),
      findsNothing,
    );
  });

  testWidgets('clear failure is distinct and rereads persisted value', (
    tester,
  ) async {
    final history = _FakeHistory()
      ..clearCallback = () async => throw StateError('clear');
    await _open(tester, history);
    await _confirmClear(tester);
    await tester.pumpAndSettle();
    expect(history.clears, 1);
    expect(history.reads, 2);
    expect(
      find.text(
        'Couldn’t confirm received notifications were cleared for this account and device.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('successful clear does not erase unresolved retention failure', (
    tester,
  ) async {
    final history = _FakeHistory();
    history.select = (_) async => throw StateError('select');
    await _open(tester, history);
    await tester.tap(find.text('90 days'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Couldn’t confirm the retention change for this account and device.',
      ),
      findsOneWidget,
    );
    await _confirmClear(tester);
    await tester.pumpAndSettle();
    expect(history.selections, [90]);
    expect(history.clears, 1);
    expect(
      find.text(
        'Couldn’t confirm the retention change for this account and device.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Received notifications for this account and device were cleared.',
      ),
      findsOneWidget,
    );
  });

  for (final locale in ['en', 'tr']) {
    testWidgets(
      '$locale clear confirmation waits for completion and survives retry',
      (tester) async {
        final pending = Completer<void>();
        final history = _FakeHistory()..clearCallback = () => pending.future;
        history.read = () => history.reads == 2
            ? Future.error(StateError('refresh'))
            : Future.value(30);
        await _open(tester, history, locale: Locale(locale));
        final clearLabel = locale == 'en'
            ? 'Clear received notifications'
            : 'Alınan bildirimleri temizle';
        final success = locale == 'en'
            ? 'Received notifications for this account and device were cleared.'
            : 'Bu hesap ve cihazın alınan bildirimleri temizlendi.';
        await tester.ensureVisible(find.text(clearLabel));
        await tester.tap(find.text(clearLabel));
        await tester.pumpAndSettle();
        await tester.tap(find.text(locale == 'en' ? 'Clear' : 'Temizle'));
        await tester.pump();
        expect(find.text(success), findsNothing);
        expect(history.clears, 1);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text(success), findsOneWidget);
        final retry = find.text(locale == 'en' ? 'Retry' : 'Yeniden dene');
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(find.text(success), findsOneWidget);
        expect(history.reads, 3);
        expect(history.clears, 1);
        expect(history.selections, isEmpty);
      },
    );
  }

  for (final clear in [false, true]) {
    testWidgets(
      'read retry after ${clear ? "clear" : "selection"} is read-only',
      (tester) async {
        final history = _FakeHistory();
        history.read = () => history.reads == 2
            ? Future.error(StateError('refresh'))
            : Future.value(history.persistedDays);
        history.select = (value) async => history.persistedDays = value;
        await _open(tester, history);
        if (clear) {
          await _confirmClear(tester);
        } else {
          await tester.tap(find.text('90 days'));
        }
        await tester.pumpAndSettle();
        expect(find.text('Couldn’t load history settings.'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(history.reads, 3);
        expect(history.clears, clear ? 1 : 0);
        expect(history.selections, clear ? isEmpty : [90]);
        expect(
          tester
              .widget<ChoiceChip>(
                find.widgetWithText(ChoiceChip, clear ? '30 days' : '90 days'),
              )
              .selected,
          isTrue,
        );
      },
    );
  }

  testWidgets('Back during mutation tolerates late completion', (tester) async {
    final pending = Completer<void>();
    final history = _FakeHistory()..select = (_) => pending.future;
    await _open(tester, history);
    await tester.tap(find.text('90 days'));
    await tester.pump();
    final staleClear = tester
        .widget<HistorySettingsScreen>(find.byType(HistorySettingsScreen))
        .onClear;
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    staleClear();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(history.selections, [90]);
    expect(history.clears, 0);
  });

  testWidgets(
    'failed mutation notice survives failed read and read-only retry',
    (tester) async {
      final history = _FakeHistory();
      history.select = (_) async => throw StateError('select');
      history.read = () => history.reads == 2
          ? Future.error(StateError('refresh'))
          : Future.value(30);
      await _open(tester, history);
      await tester.tap(find.text('90 days'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(history.reads, 3);
      expect(history.selections, [90]);
      expect(
        find.text(
          'Couldn’t confirm the retention change for this account and device.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Back is available while initial read is pending', (
    tester,
  ) async {
    final pending = Completer<int>();
    final history = _FakeHistory()..read = () => pending.future;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localHistoryFacadeProvider.overrideWithValue(history)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const HistorySettingsRoute()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    pending.complete(30);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final locale in ['en', 'tr']) {
    testWidgets('stale clear confirmation cannot affect switched account ($locale)', (
      tester,
    ) async {
      final account = _Account();
      final history = _FakeHistory()..count = 0;
      addTearDown(account.controller.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountControllerProvider.overrideWith((ref) => account),
            localHistoryFacadeProvider.overrideWithValue(history),
            localStorageFacadeProvider.overrideWithValue(_FakeStorage()),
          ],
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const HistorySettingsRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'tr'
              ? 'Bu hesap ve cihazda alınan bildirim: 0'
              : 'Received notifications for this account and device: 0',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          locale == 'tr'
              ? 'Bu hesap ve cihazın aldığı uygulama bildirimleri. Önceki yerel kayıtlar ve diğer hesapların geçmişi korunur.'
              : 'Received app notifications for this account and device. Earlier local records and other accounts’ history are kept.',
        ),
        findsOneWidget,
      );
      final clear = locale == 'tr'
          ? 'Alınan bildirimleri temizle'
          : 'Clear received notifications';
      await tester.ensureVisible(find.text(clear));
      await tester.tap(find.text(clear));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'tr'
              ? 'Yalnızca bu hesap ve cihazın aldığı uygulama bildirimleri silinecek. Önceki yerel kayıtlar, diğer hesapların geçmişi ve eşleştirme korunur.'
              : 'Only received app notifications for this account and device will be deleted. Earlier local records, other accounts’ history and pairing are kept.',
        ),
        findsOneWidget,
      );
      account.switchAccount();
      await tester.pump();
      await tester.tap(find.text(locale == 'tr' ? 'Temizle' : 'Clear'));
      await tester.pumpAndSettle();
      expect(history.clears, 0);
      expect(
        find.text(
          locale == 'tr'
              ? 'Oturum değişti. Geçmiş ayarlarını yeniden aç.'
              : 'The session changed. Reopen history settings.',
        ),
        findsOneWidget,
      );
    });
  }
  for (final failedStep in ['stop', 'queue']) {
    test('device reset stops on $failedStep failure', () async {
      final operations = <String>[];
      final container = ProviderContainer(
        overrides: [
          syncFacadeProvider.overrideWith(
            (ref) => _ResetSync(operations, failAt: failedStep),
          ),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(settingsControllerProvider).resetDevice(),
        throwsStateError,
      );
      expect(operations, failedStep == 'stop' ? ['stop'] : ['stop', 'queue']);
    });
  }
  test(
    'device reset stops and clears queue before transactional history reset',
    () async {
      final operations = <String>[];
      final history = _FakeHistory()
        ..resetCallback = () async {
          operations.add('history');
          throw StateError('transaction failed');
        };
      final container = ProviderContainer(
        overrides: [
          syncFacadeProvider.overrideWith((ref) => _ResetSync(operations)),
          localHistoryFacadeProvider.overrideWithValue(history),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(settingsControllerProvider).resetDevice(),
        throwsStateError,
      );
      expect(operations, ['stop', 'queue', 'history']);
    },
  );
  test(
    'successful device reset removes all local data in safe order',
    () async {
      final operations = <String>[];
      final history = _FakeHistory()
        ..resetCallback = () async {
          operations.add('history');
        };
      final container = ProviderContainer(
        overrides: [
          syncFacadeProvider.overrideWith((ref) => _ResetSync(operations)),
          localHistoryFacadeProvider.overrideWithValue(history),
          callFacadeProvider.overrideWith((ref) => _ResetCalls(operations)),
          smsFacadeProvider.overrideWith((ref) => _ResetSms(operations)),
          notificationFacadeProvider.overrideWith(
            (ref) => _ResetNotifications(operations),
          ),
          peerFacadeProvider.overrideWith((ref) => _ResetPeer(operations)),
          settingsResetIdentityProvider.overrideWithValue(
            _ResetIdentity(operations),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsControllerProvider).resetDevice();
      expect(operations, [
        'stop',
        'queue',
        'history',
        'calls',
        'sms',
        'notifications',
        'peer',
        'identity',
      ]);
    },
  );
}
