import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/ui/settings_action_feedback.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('tr')]) {
    for (final result in SettingsActionResult.values) {
      testWidgets('${locale.languageCode}: $result shows matching feedback', (
        tester,
      ) async {
        late AppLocalizations strings;
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  strings = AppLocalizations.of(context);
                  return TextButton(
                    onPressed: () =>
                        showSettingsActionFeedback(context, result),
                    child: const Text('action'),
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('action'));
        await tester.pump();
        final expected = switch (result) {
          SettingsActionResult.granted => strings.settingsActionGranted,
          SettingsActionResult.denied => strings.settingsActionDenied,
          SettingsActionResult.opened => strings.settingsActionOpened,
          SettingsActionResult.unavailable => strings.settingsActionUnavailable,
          SettingsActionResult.failed => strings.settingsActionFailed,
        };
        expect(find.text(expected), findsOneWidget);
      });
    }
  }
}
