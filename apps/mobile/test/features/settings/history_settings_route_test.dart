import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class _FakeHistory implements LocalHistoryFacade {
  int persistedDays = 30;
  int reads = 0;
  final selections = <int>[];
  int clears = 0;
  Future<int> Function()? read;
  Future<void> Function(int)? select;
  Future<void> Function()? clearCallback;

  @override
  Future<int> days() {
    reads++;
    return read?.call() ?? Future.value(persistedDays);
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
}

Future<void> _open(
  WidgetTester tester,
  _FakeHistory history, {
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localHistoryFacadeProvider.overrideWithValue(history)],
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
  await tester.ensureVisible(find.text('Clear local history'));
  await tester.tap(find.text('Clear local history'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Clear'));
  await tester.pump();
}

void main() {
  for (final locale in ['en', 'tr']) {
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
      await tester.tap(find.text(locale == 'en' ? 'Retry' : 'Yeniden dene'));
      await tester.pumpAndSettle();
      expect(history.reads, 2);
      expect(history.selections, isEmpty);
      expect(history.clears, 0);
      expect(find.text(locale == 'en' ? '30 days' : '30 gün'), findsOneWidget);
    });

    testWidgets('$locale mutation failures have distinct messages', (
      tester,
    ) async {
      final history = _FakeHistory();
      history.select = (_) async => throw StateError('select');
      history.clearCallback = () async => throw StateError('clear');
      await _open(tester, history, locale: Locale(locale));
      await tester.tap(find.text(locale == 'en' ? '90 days' : '90 gün'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en'
              ? 'Couldn’t confirm the local history retention change.'
              : 'Yerel geçmiş saklama süresi değişikliği doğrulanamadı.',
        ),
        findsOneWidget,
      );
      final clearLabel = locale == 'en'
          ? 'Clear local history'
          : 'Yerel geçmişi temizle';
      await tester.ensureVisible(find.text(clearLabel));
      await tester.tap(find.text(clearLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(locale == 'en' ? 'Clear' : 'Temizle'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en'
              ? 'Couldn’t confirm local history was cleared.'
              : 'Yerel geçmişin temizlendiği doğrulanamadı.',
        ),
        findsOneWidget,
      );
      expect(history.clears, 1);
    });
  }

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
      find.widgetWithText(FilledButton, 'Clear local history'),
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
    await tester.ensureVisible(find.text('Clear local history'));
    await tester.tap(find.text('Clear local history'));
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

  testWidgets(
    'retention failure rereads persisted value and identifies action',
    (tester) async {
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
        find.text('Couldn’t confirm the local history retention change.'),
        findsOneWidget,
      );
      expect(
        find.text('Couldn’t confirm local history was cleared.'),
        findsNothing,
      );
    },
  );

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
      find.text('Couldn’t confirm local history was cleared.'),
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
      find.text('Couldn’t confirm the local history retention change.'),
      findsOneWidget,
    );
    await _confirmClear(tester);
    await tester.pumpAndSettle();
    expect(history.selections, [90]);
    expect(history.clears, 1);
    expect(
      find.text('Couldn’t confirm the local history retention change.'),
      findsOneWidget,
    );
    expect(find.text('Local history clear completed.'), findsOneWidget);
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
            ? 'Clear local history'
            : 'Yerel geçmişi temizle';
        final success = locale == 'en'
            ? 'Local history clear completed.'
            : 'Yerel geçmiş temizleme işlemi tamamlandı.';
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
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(history.reads, 3);
      expect(history.selections, [90]);
      expect(
        find.text('Couldn’t confirm the local history retention change.'),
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
}
