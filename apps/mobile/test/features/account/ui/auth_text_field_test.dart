import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('localized field semantics at 320px and 200%: $locale', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TextEditingController(text: 'secret');
      addTearDown(controller.dispose);
      final l10n = await AppLocalizations.delegate.load(locale);

      Widget app({bool enabled = true, String? error}) => MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: AuthTextField(
              controller: controller,
              label: l10n.authPassword,
              password: true,
              enabled: enabled,
              errorText: error,
            ),
          ),
        ),
      );

      await tester.pumpWidget(app());
      final field = find.byType(EditableText);
      var data = tester.getSemantics(field).getSemanticsData();
      expect(data.label, l10n.authPassword);
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.flagsCollection.isObscured, isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      expect(find.bySemanticsLabel(l10n.authPassword), findsOneWidget);
      final show = find.byTooltip(l10n.authShowPassword);
      expect(show, findsOneWidget);
      expect(
        tester.getSemantics(show).getSemanticsData().tooltip,
        l10n.authShowPassword,
      );
      expect(
        tester
            .getSemantics(show)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      await tester.tap(show);
      await tester.pumpAndSettle();
      data = tester.getSemantics(field).getSemanticsData();
      expect(data.label, l10n.authPassword);
      expect(data.flagsCollection.isObscured, isFalse);
      final hide = find.byTooltip(l10n.authHidePassword);
      expect(hide, findsOneWidget);
      expect(
        tester.getSemantics(hide).getSemanticsData().tooltip,
        l10n.authHidePassword,
      );

      await tester.pumpWidget(app(enabled: false, error: l10n.authRequired));
      await tester.pumpAndSettle();
      data = tester.getSemantics(field).getSemanticsData();
      expect(data.label, contains(l10n.authPassword));
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
      expect(find.bySemanticsLabel(l10n.authRequired), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('invalid email remains accessible and editable: $locale', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TextEditingController(text: 'invalid');
      addTearDown(controller.dispose);
      final l10n = await AppLocalizations.delegate.load(locale);

      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: AuthTextField(
                controller: controller,
                label: l10n.authEmail,
                errorText: l10n.authInvalidEmail,
                keyboardType: TextInputType.emailAddress,
              ),
            ),
          ),
        ),
      );

      final field = find.byType(EditableText);
      var data = tester.getSemantics(field).getSemanticsData();
      expect(data.label, l10n.authEmail);
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      expect(data.flagsCollection.isObscured, isFalse);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(find.bySemanticsLabel(l10n.authEmail), findsOneWidget);
      final error = find.bySemanticsLabel(l10n.authInvalidEmail);
      expect(error, findsOneWidget);
      expect(
        tester.getSemantics(error).getSemanticsData().label,
        l10n.authInvalidEmail,
      );
      expect(find.byType(IconButton), findsNothing);
      await tester.tap(field);
      await tester.pumpAndSettle();
      data = tester.getSemantics(field).getSemanticsData();
      expect(data.hasAction(SemanticsAction.setText), isTrue);
      await tester.enterText(field, 'person@example.com');
      expect(controller.text, 'person@example.com');
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
