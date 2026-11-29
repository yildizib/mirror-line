import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  void noop() {}
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String locale = 'en',
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildMirrorLineTheme(Brightness.light),
      locale: Locale(locale),
      supportedLocales: const [Locale('en'), Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: screen,
    ),
  );

  testWidgets(
    'MP01–MP02 deny does not block Main or request Source capabilities',
    (tester) async {
      var continues = 0;
      var requests = 0;
      var settings = 0;
      await show(
        tester,
        MainNotificationPermissionScreen(
          state: PermissionPresentation.denied,
          onAllow: () => requests++,
          onContinue: () => continues++,
          onSettings: () => settings++,
        ),
      );
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      expect(continues, 1);
      expect(requests, 0);
      expect(settings, 0);
      expect(find.text('Call monitoring'), findsNothing);
      expect(find.text('Contacts'), findsNothing);
      await show(
        tester,
        MainNotificationPermissionScreen(
          state: PermissionPresentation.permanentlyDenied,
          onAllow: () => requests++,
          onContinue: () => continues++,
          onSettings: () => settings++,
        ),
      );
      expect(find.text('Allow'), findsNothing);
      await tester.ensureVisible(find.text('Open Settings'));
      await tester.tap(find.text('Open Settings'));
      expect(settings, 1);
    },
  );

  testWidgets(
    'SP02–SP08 unavailable never offers a broken request, denial stays optional',
    (tester) async {
      for (final capability in SourceCapability.values) {
        var requested = 0;
        var continued = 0;
        await show(
          tester,
          SourceCapabilityPermissionScreen(
            capability: capability,
            state: PermissionPresentation.unavailable,
            onRequest: () => requested++,
            onSettings: () => requested++,
            onContinue: () => continued++,
          ),
        );
        expect(find.text('Allow'), findsNothing);
        expect(find.text('Open Settings'), findsNothing);
        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        expect(continued, 1);
        expect(requested, 0);
      }
    },
  );

  testWidgets(
    'permission steps route settings separately and never invent grants',
    (tester) async {
      var settings = 0;
      var requested = 0;
      await show(
        tester,
        SourceCapabilityPermissionScreen(
          capability: SourceCapability.apps,
          state: PermissionPresentation.notRequested,
          onRequest: () => requested++,
          onSettings: () => settings++,
          onContinue: noop,
        ),
      );
      await tester.ensureVisible(find.text('Open Settings'));
      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(settings, 1);
      expect(requested, 0);
      expect(find.text('Active'), findsNothing);
    },
  );

  testWidgets(
    'all permission states and overview variants fit 320px, 200%, both languages',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final locale in ['tr', 'en']) {
        for (final state in PermissionPresentation.values) {
          await show(
            tester,
            MainNotificationPermissionScreen(
              state: state,
              onAllow: noop,
              onContinue: noop,
              onSettings: noop,
            ),
            locale: locale,
          );
          expect(tester.takeException(), isNull);
          for (final capability in SourceCapability.values) {
            await show(
              tester,
              SourceCapabilityPermissionScreen(
                capability: capability,
                state: state,
                onRequest: noop,
                onSettings: noop,
                onContinue: noop,
                onSkip: noop,
              ),
              locale: locale,
            );
            expect(
              tester.takeException(),
              isNull,
              reason: '$locale $capability $state',
            );
          }
        }
        for (final summary in [false, true]) {
          for (final states in [
            <SourceCapability, PermissionPresentation>{},
            {SourceCapability.calls: PermissionPresentation.granted},
            {
              for (final capability in SourceCapability.values)
                capability: PermissionPresentation.granted,
            },
            {SourceCapability.sms: PermissionPresentation.denied},
          ]) {
            await show(
              tester,
              SourcePermissionOverviewScreen(
                states: states,
                summary: summary,
                onCapability: (_) {},
                onContinue: noop,
              ),
              locale: locale,
            );
            expect(tester.takeException(), isNull);
            expect(find.byType(PermissionStatus), findsNWidgets(7));
          }
        }
      }
    },
  );

  testWidgets('status has readable semantic text and minimum action targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      SourceCapabilityPermissionScreen(
        capability: SourceCapability.calls,
        state: PermissionPresentation.granted,
        onRequest: noop,
        onSettings: noop,
        onContinue: noop,
      ),
    );
    expect(find.bySemanticsLabel('Active'), findsOneWidget);
    expect(find.byType(FeatureStatusLabel), findsOneWidget);
    final button = find.widgetWithText(TextButton, 'Continue');
    await tester.ensureVisible(button);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    handle.dispose();
  });
}
