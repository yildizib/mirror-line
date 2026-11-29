import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/facade/terms_document_facade.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/terms_document_screen.dart';
import 'package:mirrorline/features/account/ui_service/terms_document_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Terms implements TermsDocumentGateway {
  final locales = <String>[];
  final requests = <Completer<Map<String, Object?>>>[];

  @override
  Future<Map<String, Object?>> currentTerms(String locale) {
    locales.add(locale);
    final request = Completer<Map<String, Object?>>();
    requests.add(request);
    return request.future;
  }
}

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets(
      'registration opens localized terms independently of checkbox $locale',
      (tester) async {
        final terms = _Terms();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              termsDocumentControllerProvider.overrideWithValue(
                TermsDocumentController(TermsDocumentFacade(terms)),
              ),
            ],
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: locale,
              supportedLocales: const [Locale('en'), Locale('tr')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const PrimaryAppShell(),
            ),
          ),
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(WelcomeScreen)),
        );
        await tester.tap(
          find.widgetWithText(OutlinedButton, l.authCreateAccount),
        );
        await tester.pumpAndSettle();
        final checkbox = find.byType(CheckboxListTile);
        final link = find.widgetWithText(TextButton, l.termsDocumentTitle);
        expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(TermsDocumentScreen), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(terms.locales, [locale.languageCode]);
        terms.requests.last.completeError(
          const AccountApiException('NETWORK_ERROR'),
        );
        await tester.pumpAndSettle();
        expect(find.text(l.stateOffline), findsOneWidget);
        await tester.tap(find.text(l.termsDocumentRetry));
        await tester.pump();
        terms.requests.last.complete({
          'version': 3,
          'locale': locale.languageCode,
          'title': 'Synthetic legal title',
          'body': 'Synthetic legal document body',
        });
        await tester.pumpAndSettle();
        expect(terms.locales, [locale.languageCode, locale.languageCode]);
        expect(find.text(l.termsDocumentVersion(3)), findsOneWidget);
        expect(find.byType(SelectableText), findsOneWidget);
        expect(find.text('Synthetic legal document body'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pump();
        terms.requests.last.completeError(
          const AccountApiException('TERMS_NOT_AVAILABLE'),
        );
        await tester.pumpAndSettle();
        expect(find.text(l.termsDocumentUnavailable), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
      },
    );
  }
}
