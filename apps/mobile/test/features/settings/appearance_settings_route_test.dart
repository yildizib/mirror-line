import 'dart:async';
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/facade/appearance_preference_facade.dart';
import 'package:mirrorline/features/settings/ui/appearance_settings_route.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class _Facade extends AppearancePreferenceFacade {
  ThemeMode initial = ThemeMode.system;
  Completer<bool>? operation;
  int calls = 0;
  ThemeMode? requested;

  @override
  Future<ThemeMode> read() async => initial;

  @override
  Future<bool> write(ThemeMode mode) {
    calls++;
    requested = mode;
    return (operation = Completer<bool>()).future;
  }
}

void main() {
  for (final (locale, labels, saving, failure, retry, unavailable) in [
    (
      'en',
      ['System', 'Light', 'Dark'],
      'Saving…',
      'Couldn’t save the appearance preference.',
      'Retry',
      'Hide previews',
    ),
    (
      'tr',
      ['Sistem', 'Açık', 'Koyu'],
      'Kaydediliyor…',
      'Görünüm tercihi kaydedilemedi.',
      'Yeniden dene',
      'Önizlemeleri gizle',
    ),
  ]) {
    testWidgets('$locale saved choice, pending, failure and retry', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      final facade = _Facade()..initial = ThemeMode.light;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appearancePreferenceFacadeProvider.overrideWithValue(facade),
          ],
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: buildMirrorLineTheme(Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const AppearanceSettingsRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale == 'en' ? 'Currently: Dark theme' : 'Şu an: Koyu tema',
        ),
        findsOneWidget,
      );

      void expectChoices(int selected, {bool pending = false}) {
        for (var i = 0; i < labels.length; i++) {
          final node = tester.getSemantics(find.bySemanticsLabel(labels[i]));
          final data = node.getSemanticsData();
          expect(
            data.flagsCollection.isChecked,
            i == selected ? CheckedState.isTrue : CheckedState.isFalse,
          );
          expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
          expect(
            data.flagsCollection.isEnabled,
            pending ? Tristate.isFalse : Tristate.isTrue,
          );
        }
      }

      expectChoices(1);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, unavailable))
            .onTap,
        isNull,
      );
      final previewSemantics = tester
          .getSemantics(find.text(unavailable))
          .getSemanticsData();
      expect(previewSemantics.flagsCollection.isEnabled, Tristate.isFalse);
      expect(previewSemantics.hasAction(SemanticsAction.tap), isFalse);
      expect(
        find.text(
          locale == 'en' ? 'Unavailable here.' : 'Burada kullanılamıyor.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(unavailable), warnIfMissed: false);
      expect(facade.calls, 0);
      await tester.ensureVisible(find.text(labels[2]));
      final targetNode = tester.getSemantics(find.bySemanticsLabel(labels[2]));
      // The test view owns this node.
      // ignore: deprecated_member_use
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        targetNode.id,
        SemanticsAction.tap,
      );
      await tester.pump();
      expect(facade.calls, 1);
      expect(facade.requested, ThemeMode.dark);
      expectChoices(1, pending: true);
      expect(find.text(saving), findsOneWidget);
      await tester.tap(find.text(labels[1]), warnIfMissed: false);
      expect(facade.calls, 1);
      facade.operation!.complete(false);
      await tester.pumpAndSettle();
      expectChoices(1);
      expect(find.text(failure), findsOneWidget);
      final staleRetry = tester
          .widget<RecoveryNotice>(find.byType(RecoveryNotice))
          .onAction!;
      await tester.ensureVisible(find.text(retry));
      await tester.tap(find.text(retry));
      await tester.pump();
      expect(facade.calls, 2);
      expectChoices(1, pending: true);
      staleRetry();
      expect(facade.calls, 2);
      facade.operation!.complete(false);
      await tester.pumpAndSettle();
      staleRetry();
      await tester.pump();
      expect(facade.calls, 2);
      await tester.ensureVisible(find.text(labels[0]));
      await tester.tap(find.text(labels[0]));
      await tester.pump();
      expect(facade.calls, 3);
      expect(facade.requested, ThemeMode.system);
      facade.operation!.complete(false);
      await tester.pumpAndSettle();
      staleRetry();
      await tester.pump();
      expect(facade.calls, 3);
      await tester.ensureVisible(find.text(labels[2]));
      await tester.tap(find.text(labels[2]));
      await tester.pump();
      expect(facade.calls, 4);
      facade.operation!.complete(true);
      await tester.pumpAndSettle();
      expectChoices(2);
      await tester.pumpWidget(const SizedBox());
      staleRetry();
      await tester.pump();
      expect(facade.calls, 4);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
