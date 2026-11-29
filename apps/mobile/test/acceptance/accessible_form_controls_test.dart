import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  Widget app(Widget child, Locale locale, Brightness brightness) => MaterialApp(
    theme: buildMirrorLineTheme(brightness),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(2)),
      child: child!,
    ),
    home: child,
  );

  Future<void> setup(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget signIn([SignInViewModel model = const SignInViewModel()]) =>
      SignInScreen(
        viewModel: model,
        onSubmit: (_, _) {},
        onForgotPassword: () {},
        onCreateAccount: () {},
        onBack: () {},
      );

  bool containsPrimaryFocus(WidgetTester tester, Finder control) {
    final element = tester.element(control);
    var focused = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
      parent,
    ) {
      if (parent == element) focused = true;
      return !focused;
    });
    return focused;
  }

  double contrast(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
  }

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final brightness in Brightness.values) {
      final variant = '${locale.languageCode} ${brightness.name}';
      testWidgets('sign-in controls and keyboard traversal $variant', (
        tester,
      ) async {
        await setup(tester);
        await tester.pumpWidget(app(signIn(), locale, brightness));
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(2));
        for (final field in fields.evaluate()) {
          final rect = tester.getRect(find.byWidget(field.widget));
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
        }
        final visibility = find.byType(IconButton);
        expect(visibility, findsOneWidget);
        expect(tester.getSize(visibility).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(visibility).height, greaterThanOrEqualTo(48));

        final decoratorFinder = find.descendant(
          of: fields.first,
          matching: find.byType(InputDecorator),
        );
        var decorator = tester.widget<InputDecorator>(decoratorFinder);
        final border = decorator.decoration.enabledBorder!.borderSide;
        final theme = Theme.of(tester.element(fields.first));
        expect(border.width, greaterThan(0));
        expect(
          contrast(border.color, decorator.decoration.fillColor!),
          greaterThanOrEqualTo(3),
        );
        expect(
          contrast(border.color, theme.scaffoldBackgroundColor),
          greaterThanOrEqualTo(3),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, fields.at(0)), isTrue);
        decorator = tester.widget<InputDecorator>(decoratorFinder);
        expect(decorator.isFocused, isTrue);
        final focusedBorder = decorator.decoration.focusedBorder!.borderSide;
        expect(focusedBorder.width, greaterThan(border.width));
        expect(
          contrast(focusedBorder.color, decorator.decoration.fillColor!),
          greaterThanOrEqualTo(3),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, fields.at(1)), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, visibility), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final buttons = find.byType(TextButton);
        expect(buttons, findsNWidgets(3));
        for (final control in [
          find.byType(FilledButton),
          ...buttons.evaluate().map((element) => find.byWidget(element.widget)),
        ]) {
          expect(tester.getSize(control).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
        }
        expect(containsPrimaryFocus(tester, buttons.first), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, find.byType(FilledButton)), isTrue);
        final focusedButtonMaterials = tester.widgetList<Material>(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.byType(Material),
          ),
        );
        expect(
          focusedButtonMaterials.any(
            (material) =>
                material.shape is OutlinedBorder &&
                (material.shape! as OutlinedBorder).side.width >= 2 &&
                (material.shape! as OutlinedBorder).side.style !=
                    BorderStyle.none,
          ),
          isTrue,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, buttons.at(1)), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(containsPrimaryFocus(tester, buttons.last), isTrue);
      });

      testWidgets('disabled and error feedback semantics $variant', (
        tester,
      ) async {
        await setup(tester);
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          app(
            signIn(
              const SignInViewModel(
                state: AccountRequestState.submitting,
                emailError: 'Email error',
                passwordError: 'Password error',
              ),
            ),
            locale,
            brightness,
          ),
        );
        await tester.pump();
        expect(
          tester
              .widgetList<TextField>(find.byType(TextField))
              .every((f) => !f.enabled!),
          isTrue,
        );
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(find.bySemanticsLabel(RegExp('Email error')), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('Password error')), findsWidgets);
        semantics.dispose();
      });

      testWidgets('welcome and settings controls are sized $variant', (
        tester,
      ) async {
        await setup(tester);
        await tester.pumpWidget(
          app(
            WelcomeScreen(onSignIn: () {}, onCreateAccount: () {}),
            locale,
            brightness,
          ),
        );
        await tester.pumpAndSettle();
        for (final finder in [
          find.byType(FilledButton),
          find.byType(OutlinedButton),
        ]) {
          expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        }
        await tester.pumpWidget(
          app(
            LanguageSettingsScreen(
              language: locale.languageCode,
              onChanged: (_) {},
              onBack: () {},
            ),
            locale,
            brightness,
          ),
        );
        await tester.pumpAndSettle();
        final rows = find.byType(ListTile);
        expect(rows, findsNWidgets(2));
        for (final row in rows.evaluate()) {
          final finder = find.byWidget(row.widget);
          expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        }
      });
    }
  }
}
