import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final landscape in [false, true]) {
      testWidgets('session rows expose distinct actionable names '
          '${locale.languageCode} ${landscape ? "landscape" : "portrait"}', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = landscape
            ? const Size(640, 320)
            : const Size(320, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();

        final sessions = [
          SessionPresentation(
            label: 'Phone Alpha',
            lastLogin: DateTime.utc(2025, 1, 2, 12),
            status: SessionPresentationStatus.current,
          ),
          SessionPresentation(
            label: 'Phone Beta',
            lastLogin: DateTime.utc(2025, 2, 3, 15),
            status: SessionPresentationStatus.active,
          ),
        ];
        final selected = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: ActiveSessionsScreen(
              state: SecurityListState.populated,
              sessions: sessions,
              onSession: selected.add,
              onRetry: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final context = tester.element(find.byType(ActiveSessionsScreen));
        final labels = <String>[];
        for (var i = 0; i < sessions.length; i++) {
          final row = find.byType(ApprovedRow).at(i);
          final button = find.descendant(
            of: row,
            matching: find.byType(TextButton),
          );
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final size = tester.getSize(button);
          expect(size.height, greaterThanOrEqualTo(48));
          expect(size.width, greaterThanOrEqualTo(48));
          expect(
            tester
                .getRect(find.byType(Scrollable).first)
                .contains(tester.getCenter(button)),
            isTrue,
          );
          final node = tester.getSemantics(row);
          final data = node.getSemanticsData();
          labels.add(data.label);
          expect(data.label, contains(sessions[i].label));
          expect(
            data.label,
            contains(localActivityTime(context, sessions[i].lastLogin)),
          );
          expect(
            data.label,
            contains(
              i == 0
                  ? (locale.languageCode == 'tr' ? 'Bu oturum' : 'This session')
                  : (locale.languageCode == 'tr' ? 'Etkin' : 'Active'),
            ),
          );
          expect(
            data.label,
            contains(
              locale.languageCode == 'tr' ? 'Ayrıntıları gör' : 'View details',
            ),
          );
          expect(data.flagsCollection.isButton, isTrue);
          expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
          node.owner!.performAction(node.id, ui.SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(selected, List.generate(i + 1, (index) => index));
          expect(tester.takeException(), isNull);
        }
        expect(labels[0], isNot(labels[1]));
        semantics.dispose();
      });
    }
  }
}
