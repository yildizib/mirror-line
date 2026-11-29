import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/ui/relay_test_screen.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  Widget screen({
    Locale locale = const Locale('en'),
    bool enabled = false,
    bool busy = false,
    bool available = true,
    List<RelayTestPeerPresentation> peers = const [
      RelayTestPeerPresentation(value: 'secret-id', label: 'Family phone'),
    ],
    ValueChanged<bool>? onConsent,
    VoidCallback? onSend,
    VoidCallback? onCheck,
    VoidCallback? onRefresh,
    bool countsAvailable = true,
    RelayTestProblem? problem,
    VoidCallback? onRefreshCounts,
    String? selectedOverride,
    double scale = 1,
  }) => MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: RelayTestScreen(
      peers: peers,
      selectedPeer: peers.isEmpty
          ? null
          : (selectedOverride ?? peers.first.value),
      enabled: enabled,
      busy: busy,
      available: available,
      queued: 1,
      accepted: 2,
      received: 3,
      uncertain: 4,
      onSelectPeer: (_) {},
      onConsent: onConsent ?? (_) {},
      onSend: onSend ?? () {},
      onCheck: onCheck ?? () {},
      onRetry: () {},
      onRefresh: onRefresh ?? () {},
      countsAvailable: countsAvailable,
      problem: problem,
      onRefreshCounts: onRefreshCounts ?? () {},
      onBack: () {},
    ),
  );

  testWidgets('consent and manual actions are explicit and safe', (
    tester,
  ) async {
    var consent = false;
    var sent = 0;
    var checked = 0;
    await tester.pumpWidget(
      screen(
        onConsent: (value) => consent = value,
        onSend: () => sent++,
        onCheck: () => checked++,
      ),
    );
    expect(find.textContaining('Pairing is not consent'), findsOneWidget);
    expect(
      find.textContaining('Server acceptance does not mean delivery'),
      findsOneWidget,
    );
    expect(find.text('secret-id'), findsNothing);
    expect(find.text('Family phone'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(SwitchListTile));
    expect(consent, isTrue);
    await tester.pumpWidget(
      screen(enabled: true, onSend: () => sent++, onCheck: () => checked++),
    );
    await tester.ensureVisible(find.text('Send test message'));
    await tester.tap(find.text('Send test message'));
    await tester.ensureVisible(find.text('Check now'));
    await tester.tap(find.text('Check now'));
    expect(sent, 1);
    expect(checked, 1);
    expect(find.text('Queued: 1'), findsOneWidget);
    expect(find.text('Server accepted: 2'), findsOneWidget);
    expect(find.text('Received: 3'), findsOneWidget);
    expect(find.text('Uncertain: 4'), findsOneWidget);
  });

  testWidgets('distinct unavailable, busy and no peer states', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(screen(available: false));
    expect(find.text('Test unavailable.'), findsOneWidget);
    await tester.pumpWidget(screen(busy: true));
    expect(find.text('Working.'), findsOneWidget);
    await tester.pumpWidget(screen(peers: [], onRefresh: () => refreshes++));
    expect(find.text('No verified phones.'), findsOneWidget);
    await tester.ensureVisible(find.text('Refresh phones'));
    await tester.tap(find.text('Refresh phones'));
    expect(refreshes, 1);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('counts pending and unavailable are not zero counts', (
    tester,
  ) async {
    await tester.pumpWidget(screen(countsAvailable: false, busy: true));
    expect(find.text('Counts pending.'), findsOneWidget);
    expect(find.text('Queued: 1'), findsNothing);
    await tester.pumpWidget(screen(countsAvailable: false));
    expect(find.text('Counts unavailable.'), findsOneWidget);
  });

  testWidgets('selection follows controller updates', (tester) async {
    const peers = [
      RelayTestPeerPresentation(value: 'one', label: 'First phone'),
      RelayTestPeerPresentation(value: 'two', label: 'Second phone'),
    ];
    await tester.pumpWidget(screen(peers: peers, selectedOverride: 'one'));
    expect(find.text('First phone'), findsOneWidget);
    await tester.pumpWidget(screen(peers: peers, selectedOverride: 'two'));
    expect(find.text('First phone'), findsNothing);
    expect(find.text('Second phone'), findsOneWidget);
  });

  testWidgets(
    'localized typed failures and local count reload without consent',
    (tester) async {
      var reloads = 0;
      await tester.pumpWidget(
        screen(
          problem: RelayTestProblem.countsUnavailable,
          onRefreshCounts: () => reloads++,
        ),
      );
      expect(find.textContaining('Counts could not be loaded'), findsOneWidget);
      await tester.ensureVisible(find.text('Reload local counts'));
      await tester.tap(find.text('Reload local counts'));
      expect(reloads, 1);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false,
      );
      await tester.pumpWidget(screen(problem: RelayTestProblem.sessionExpired));
      expect(find.textContaining('Sign in and opt in again'), findsOneWidget);
      await tester.pumpWidget(
        screen(locale: const Locale('tr'), problem: RelayTestProblem.blocked),
      );
      expect(
        find.textContaining('güvenlik doğrulaması gerekli'),
        findsOneWidget,
      );
    },
  );

  testWidgets('consent can be withdrawn while busy', (tester) async {
    bool? consent;
    await tester.pumpWidget(
      screen(enabled: true, busy: true, onConsent: (value) => consent = value),
    );
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    expect(consent, isFalse);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('Turkish small screen at 200% remains scrollable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      screen(locale: const Locale('tr'), enabled: true, scale: 2),
    );
    expect(find.text('Bağlantı testi'), findsOneWidget);
    await tester.ensureVisible(find.text('Şimdi kontrol et'));
    expect(tester.takeException(), isNull);
  });
}
