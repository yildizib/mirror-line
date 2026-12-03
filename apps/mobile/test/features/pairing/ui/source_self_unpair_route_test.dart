import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/ui_service/source_self_unpair_controller.dart';
import 'package:mirrorline/features/pairing/ui/source_self_unpair_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Account implements AccountSessionFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends SourceSelfUnpairController {
  _Controller() : super(_Account(), const Stream<int>.empty());
  int calls = 0;
  Completer<bool>? result;
  int cleanupRetries = 0;
  void setStateForTest(SourceSelfUnpairState value) {
    state = value;
    notifyListeners();
  }

  void failCleanup() {
    state = const SourceSelfUnpairState(error: SourceSelfUnpairError.cleanup);
    notifyListeners();
  }

  @override
  Future<bool> retryCleanup() async {
    cleanupRetries++;
    state = const SourceSelfUnpairState(success: true);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> remove(String password) async {
    calls++;
    state = const SourceSelfUnpairState(busy: true);
    notifyListeners();
    final success = await result!.future;
    state = success
        ? const SourceSelfUnpairState(success: true)
        : const SourceSelfUnpairState(error: SourceSelfUnpairError.uncertain);
    notifyListeners();
    return success;
  }
}

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets(
      'unavailable and denied retain password; invalidation clears it $language',
      (tester) async {
        final tr = language == 'tr';
        final controller = _Controller();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sourceSelfUnpairControllerProvider.overrideWith(
                (ref) => controller,
              ),
            ],
            child: MaterialApp(
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: SourceSelfUnpairRoute(
                onSignIn: () => fail('unexpected sign in'),
              ),
            ),
          ),
        );
        await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'secret');
        final password = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        controller.setStateForTest(
          const SourceSelfUnpairState(error: SourceSelfUnpairError.unavailable),
        );
        await tester.pump();
        expect(
          find.text(
            tr
                ? 'Bu işlem kullanılamıyor. Geçerli oturumunu ve cihaz durumunu kontrol edip yeniden dene.'
                : 'This action is unavailable. Check your current session and device status, then try again.',
          ),
          findsOneWidget,
        );
        expect(password.text, 'secret');
        expect(controller.calls, 0);
        controller.setStateForTest(
          const SourceSelfUnpairState(error: SourceSelfUnpairError.denied),
        );
        await tester.pump();
        expect(password.text, 'secret');
        controller.setStateForTest(
          const SourceSelfUnpairState(invalidated: true),
        );
        await tester.pump();
        expect(password.text, isEmpty);
        expect(
          find.text(tr ? 'Oturum değişti' : 'Session changed'),
          findsOneWidget,
        );
      },
    );
    testWidgets('confirmed removal retries only local cleanup $language', (
      tester,
    ) async {
      final tr = language == 'tr';
      final controller = _Controller();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourceSelfUnpairControllerProvider.overrideWith(
              (ref) => controller,
            ),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: SourceSelfUnpairRoute(onSignIn: () {}),
          ),
        ),
      );
      await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'secret');
      final password = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.failCleanup();
      await tester.pump();
      expect(password.text, isEmpty);
      expect(
        find.text(
          tr
              ? 'Sunucu bağlantıyı kaldırdı, ancak bu cihazdaki temizlik tamamlanamadı.'
              : 'The server removed the connection, but cleanup on this device could not be completed.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, tr ? 'Vazgeç' : 'Cancel'),
            )
            .onPressed,
        isNull,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SourceSelfUnpairRoute), findsOneWidget);
      await tester.tap(
        find.text(tr ? 'Temizlemeyi yeniden dene' : 'Retry cleanup'),
      );
      await tester.pump();
      expect(controller.cleanupRetries, 1);
      expect(controller.calls, 0);
      expect(
        find.text(tr ? 'Bağlantı kaldırıldı' : 'Connection removed'),
        findsOneWidget,
      );
    });
    testWidgets(
      'Source warning, pending, uncertain and confirmed result $language',
      (tester) async {
        final tr = language == 'tr';
        final controller = _Controller();
        var signedIn = 0;
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sourceSelfUnpairControllerProvider.overrideWith(
                (ref) => controller,
              ),
            ],
            child: MaterialApp(
              theme: buildMirrorLineTheme(Brightness.light),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: SourceSelfUnpairRoute(onSignIn: () => signedIn++),
            ),
          ),
        );
        expect(controller.calls, 0);
        await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(
                  FilledButton,
                  tr ? 'Bağlantıyı kaldır' : 'Remove connection',
                ),
              )
              .onPressed,
          isNull,
        );
        await tester.enterText(find.byType(TextField), 'secret');
        await tester.pump();
        controller.result = Completer<bool>();
        await tester.tap(
          find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        );
        await tester.pump();
        expect(controller.calls, 1);
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, tr ? 'Vazgeç' : 'Cancel'),
              )
              .onPressed,
          isNull,
        );
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(SourceSelfUnpairRoute), findsOneWidget);
        controller.result!.complete(false);
        await tester.pump();
        final message = tr
            ? 'Sonuç doğrulanamadı. Oturumunu kontrol edip yeniden dene.'
            : 'The result could not be confirmed. Check your session and try again.';
        expect(
          tester.getSemantics(find.text(message)),
          matchesSemantics(isLiveRegion: true, label: message),
        );
        expect(signedIn, 0);
        final password = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        expect(password.text, 'secret');
        controller.result = Completer<bool>();
        await tester.tap(
          find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        );
        await tester.pump();
        controller.result!.complete(true);
        await tester.pump();
        expect(password.text, isEmpty);
        expect(
          find.text(tr ? 'Bağlantı kaldırıldı' : 'Connection removed'),
          findsOneWidget,
        );
        expect(
          find.text(tr ? 'Yeni eşleştirme başlat' : 'Start new pairing'),
          findsNothing,
        );
        await tester.tap(find.text(tr ? 'Oturum aç' : 'Sign in'));
        expect(signedIn, 1);
        semantics.dispose();
      },
    );
  }
}
