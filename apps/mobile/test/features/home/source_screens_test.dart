import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/source_screens.dart';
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

  testWidgets('S01–S08 variants fit small screens and large bilingual text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final locale in ['tr', 'en']) {
      final features = {
        for (final capability in SourceCapability.values.take(5))
          capability: ApprovedStatus.values[capability.index],
      };
      for (final screen in <Widget>[
        for (final state in SourceProtection.values)
          SourceStatusScreen(
            state: state,
            features: features,
            mainName: 'Günlük Telefon',
            onAttention: noop,
            onMain: noop,
          ),
        for (final status in ApprovedStatus.values)
          ApprovedPage(
            title: 'S02',
            children: [
              SourceFeatureStatusList(
                features: {
                  for (final capability in SourceCapability.values.take(5))
                    capability: status,
                },
              ),
            ],
          ),
        for (final count in [1, 3])
          SourceAttentionScreen(
            features: Map.fromEntries(features.entries.take(count)),
            onResolve: (_) {},
            onBack: noop,
          ),
        SourcePrivacyScreen(
          sharing: const {},
          onSharingChanged: (_, _) {},
          onApps: noop,
          onContentPrivacy: noop,
        ),
        for (final state in AppSelectionState.values)
          SelectedAppsScreen(
            apps: const [
              SelectedAppPresentation(
                id: 'app',
                name: 'Takvim',
                selected: false,
              ),
            ],
            state: state,
            onChanged: (_, _) {},
            onRetry: noop,
          ),
        ContentPrivacyScreen(hidePreviews: true, onChanged: (_) {}),
        for (final available in [false, true])
          ConnectedMainScreen(
            name: 'Günlük Telefon',
            available: available,
            onRemove: noop,
          ),
      ]) {
        await show(tester, screen, locale: locale);
        expect(
          tester.takeException(),
          isNull,
          reason: '$locale ${screen.runtimeType}',
        );
      }
    }
  });

  testWidgets(
    'S05 search keeps selection controlled and never displays package identities',
    (tester) async {
      String? selected;
      bool? enabled;
      await show(
        tester,
        SelectedAppsScreen(
          apps: const [
            SelectedAppPresentation(
              id: 'private.calendar.package',
              name: 'Calendar',
              selected: false,
            ),
            SelectedAppPresentation(
              id: 'private.mail.package',
              name: 'Mail',
              selected: true,
            ),
          ],
          state: AppSelectionState.ready,
          onChanged: (id, value) {
            selected = id;
            enabled = value;
          },
          onRetry: noop,
        ),
      );
      await tester.enterText(find.byType(TextField), 'cal');
      await tester.pump();
      expect(find.text('Mail'), findsNothing);
      await tester.tap(find.byType(Switch));
      expect(selected, 'private.calendar.package');
      expect(enabled, true);
      expect(find.text('private.calendar.package'), findsNothing);
      expect(tester.widget<Switch>(find.byType(Switch)).value, false);
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pump();
      expect(find.text('No search results.'), findsOneWidget);
    },
  );

  testWidgets(
    'S03 unavailable capabilities do not offer settings retry loops',
    (tester) async {
      var requests = 0;
      await show(
        tester,
        SourceAttentionScreen(
          features: const {
            SourceCapability.calls: ApprovedStatus.unavailable,
            SourceCapability.sms: ApprovedStatus.disabled,
          },
          onResolve: (capability) {
            expect(capability, SourceCapability.sms);
            requests++;
          },
          onBack: noop,
        ),
      );
      expect(find.text('Open Settings'), findsOneWidget);
      await tester.ensureVisible(find.text('Open Settings'));
      await tester.tap(find.text('Open Settings'));
      expect(requests, 1);
    },
  );
}
