import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/facade/release_information_facade.dart';
import 'package:mirrorline/features/settings/ui/release_information_route.dart';
import 'package:mirrorline/features/settings/ui_service/release_information_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class _Facade implements ReleaseInformationFacade {
  String? installed = '1.0.0';
  int reads = 0;
  int checks = 0;
  final results = <ReleaseCheckResult>[];
  Completer<ReleaseCheckResult>? pending;
  Completer<String?>? pendingRead;
  String? opened;
  bool openResult = false;

  @override
  Future<String?> readInstalledVersion() async {
    reads++;
    return pendingRead == null ? installed : await pendingRead!.future;
  }

  @override
  Future<ReleaseCheckResult> check(String installedVersion) {
    checks++;
    return pending?.future ?? Future.value(results.removeAt(0));
  }

  @override
  Future<bool> openRelease(String stableVersion) async {
    opened = stableVersion;
    return openResult;
  }
}

Widget _app(_Facade facade, {String locale = 'en'}) => ProviderScope(
  overrides: [releaseInformationFacadeProvider.overrideWithValue(facade)],
  child: MaterialApp(
    locale: Locale(locale),
    supportedLocales: const [Locale('en'), Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(2)),
      child: child!,
    ),
    home: const ReleaseInformationRoute(),
  ),
);

void main() {
  testWidgets('explicit check, exact release, later and newer release', (
    tester,
  ) async {
    final facade = _Facade()
      ..results.addAll([
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.1.0',
        ),
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.1.0',
        ),
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.2.0',
        ),
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.1.0',
        ),
      ]);
    await tester.pumpWidget(_app(facade));
    await tester.pumpAndSettle();
    expect(facade.reads, 1);
    expect(facade.checks, 0);
    await tester.ensureVisible(find.text('Check for updates').last);
    await tester.tap(find.text('Check for updates').last);
    await tester.pumpAndSettle();
    expect(
      find.text('A new stable release is available: 1.1.0'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Open release page'));
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(facade.opened, '1.1.0');
    expect(
      find.text('Couldn’t open the release page. Try again.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Later'));
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('You chose to view release 1.1.0 later.'), findsOneWidget);
    await tester.ensureVisible(find.text('Check for updates').last);
    await tester.tap(find.text('Check for updates').last);
    await tester.pumpAndSettle();
    expect(find.text('You chose to view release 1.1.0 later.'), findsOneWidget);
    await tester.ensureVisible(find.text('Check for updates').last);
    await tester.tap(find.text('Check for updates').last);
    await tester.pumpAndSettle();
    expect(
      find.text('A new stable release is available: 1.2.0'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Later'));
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Check for updates').last);
    await tester.tap(find.text('Check for updates').last);
    await tester.pumpAndSettle();
    expect(find.text('You chose to view release 1.1.0 later.'), findsOneWidget);
  });

  testWidgets('retry reads local metadata without checking releases', (
    tester,
  ) async {
    final facade = _Facade()..installed = null;
    await tester.pumpWidget(_app(facade));
    await tester.pumpAndSettle();
    facade.installed = '1.0.0';
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(facade.reads, 2);
    expect(facade.checks, 0);
    expect(find.text('Installed version: 1.0.0'), findsOneWidget);
  });

  test('controller guards pending requests and disposal', () async {
    final facade = _Facade()..pending = Completer<ReleaseCheckResult>();
    final controller = ReleaseInformationController(facade);
    await controller.load();
    final first = controller.check();
    await controller.check();
    expect(facade.checks, 1);
    controller.dispose();
    facade.pending!.complete(const ReleaseCheckResult(ReleaseRelation.current));
    await first;
  });

  test(
    'local metadata load prevents duplicates and tolerates disposal',
    () async {
      final facade = _Facade()..pendingRead = Completer<String?>();
      final controller = ReleaseInformationController(facade);
      final first = controller.load();
      await controller.load();
      expect(facade.reads, 1);
      expect(facade.checks, 0);
      controller.dispose();
      facade.pendingRead!.complete('1.0.0');
      await first;
    },
  );

  test('check results distinguish current, newer and failure', () async {
    final facade = _Facade()
      ..results.addAll([
        const ReleaseCheckResult(ReleaseRelation.current),
        const ReleaseCheckResult(ReleaseRelation.installedNewer),
        const ReleaseCheckResult(ReleaseRelation.failed),
      ]);
    final controller = ReleaseInformationController(facade);
    addTearDown(controller.dispose);
    await controller.load();
    await controller.check();
    expect(controller.status, ReleaseInformationStatus.current);
    await controller.check();
    expect(controller.status, ReleaseInformationStatus.installedNewer);
    await controller.check();
    expect(controller.status, ReleaseInformationStatus.failed);
  });

  test('opening is bound to the version presented by the action', () async {
    final facade = _Facade()
      ..results.addAll([
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.1.0',
        ),
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.2.0',
        ),
      ]);
    final controller = ReleaseInformationController(facade);
    addTearDown(controller.dispose);
    await controller.load();
    await controller.check();
    await controller.check();
    await controller.openRelease('1.1.0');
    expect(facade.opened, isNull);
    await controller.openRelease('1.2.0');
    expect(facade.opened, '1.2.0');
  });

  for (final locale in ['en', 'tr']) {
    testWidgets('$locale current and newer versions clear on recheck', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tr = locale == 'tr';
      final facade = _Facade()..installed = '1.2.3+45';
      facade.results.addAll([
        const ReleaseCheckResult(
          ReleaseRelation.current,
          latestVersion: '1.2.3',
        ),
        const ReleaseCheckResult(
          ReleaseRelation.installedNewer,
          latestVersion: '1.1.0',
        ),
      ]);
      final check = find
          .text(tr ? 'Güncellemeleri kontrol et' : 'Check for updates')
          .last;
      final current = find.text(
        tr
            ? 'Kontrol edilen son kararlı sürüm: 1.2.3'
            : 'Latest checked stable version: 1.2.3',
      );
      final older = find.text(
        tr
            ? 'Kontrol edilen son kararlı sürüm: 1.1.0'
            : 'Latest checked stable version: 1.1.0',
      );
      await tester.pumpWidget(_app(facade, locale: locale));
      await tester.pumpAndSettle();
      expect(facade.checks, 0);
      expect(current, findsNothing);
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(current, findsOneWidget);
      await tester.ensureVisible(current);
      await tester.pumpAndSettle();
      final currentData = tester.getSemantics(current).getSemanticsData();
      expect(currentData.flagsCollection.isLiveRegion, isTrue);
      expect(currentData.label, contains('1.2.3'));
      expect(
        currentData.label,
        contains(tr ? 'kararlı sürümle aynı' : 'version matches'),
      );
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(current, findsNothing);
      expect(older, findsOneWidget);
      expect(
        find.text(
          tr
              ? 'Yüklü sürüm en son kararlı sürümden daha yeni.'
              : 'The installed version is newer than the latest stable release.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(older);
      await tester.pumpAndSettle();
      final olderData = tester.getSemantics(older).getSemanticsData();
      expect(olderData.flagsCollection.isLiveRegion, isTrue);
      expect(olderData.label, contains('1.1.0'));
      expect(olderData.label, contains(tr ? 'daha yeni' : 'version is newer'));
      facade.pending = Completer<ReleaseCheckResult>();
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pump();
      expect(older, findsNothing);
      expect(find.byType(ApprovedSkeleton), findsOneWidget);
      facade.pending!.complete(
        const ReleaseCheckResult(ReleaseRelation.failed),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ApprovedSkeleton), findsNothing);
      expect(current, findsNothing);
      expect(older, findsNothing);
      expect(find.text(tr ? 'Yeniden dene' : 'Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('$locale local metadata loading and failure are announced', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final tr = locale == 'tr';
      final facade = _Facade()..pendingRead = Completer<String?>();
      await tester.pumpWidget(_app(facade, locale: locale));
      await tester.pump();
      final loading = find.text(tr ? 'Sürüm yükleniyor…' : 'Loading version…');
      expect(loading, findsOneWidget);
      expect(
        tester
            .getSemantics(loading)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(find.byType(ApprovedSkeleton), findsOneWidget);
      facade.pendingRead!.complete(null);
      await tester.pumpAndSettle();
      final unavailable = find.textContaining(
        tr ? 'kullanılamıyor' : 'unavailable',
      );
      expect(unavailable, findsOneWidget);
      expect(
        tester
            .getSemantics(unavailable)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(find.byType(ApprovedSkeleton), findsNothing);
      expect(facade.checks, 0);
      semantics.dispose();
    });

    testWidgets('$locale narrow screen renders check, offer and failure', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tr = locale == 'tr';
      final check = find
          .text(tr ? 'Güncellemeleri kontrol et' : 'Check for updates')
          .last;
      final facade = _Facade()..pending = Completer<ReleaseCheckResult>();
      await tester.pumpWidget(_app(facade, locale: locale));
      await tester.pumpAndSettle();
      expect(facade.checks, 0);
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pump();
      expect(
        find.text(
          tr ? 'Güncellemeler kontrol ediliyor…' : 'Checking for updates…',
        ),
        findsOneWidget,
      );
      facade.pending!.complete(
        const ReleaseCheckResult(
          ReleaseRelation.available,
          latestVersion: '1.1.0',
        ),
      );
      facade.pending = null;
      await tester.pumpAndSettle();
      expect(find.textContaining('1.1.0'), findsOneWidget);
      final open = find.text(tr ? 'Sürüm sayfasını aç' : 'Open release page');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(facade.opened, '1.1.0');
      final failure = find.text(
        tr
            ? 'Sürüm sayfası açılamadı. Yeniden dene.'
            : 'Couldn’t open the release page. Try again.',
      );
      expect(failure, findsOneWidget);
      await tester.ensureVisible(failure);
      await tester.pumpAndSettle();
      final failureSemantics = tester.getSemantics(failure).getSemanticsData();
      expect(failureSemantics.flagsCollection.isLiveRegion, isTrue);
      facade.results.add(const ReleaseCheckResult(ReleaseRelation.failed));
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(find.textContaining('1.1.0'), findsNothing);
      expect(find.text(tr ? 'Yeniden dene' : 'Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('$locale narrow screen reports unavailable metadata', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final facade = _Facade()..installed = null;
      await tester.pumpWidget(_app(facade, locale: locale));
      await tester.pumpAndSettle();
      expect(facade.checks, 0);
      expect(
        find.textContaining(locale == 'tr' ? 'kullanılamıyor' : 'unavailable'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
