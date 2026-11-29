import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/passive_diagnostics_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

const _reportKey = ValueKey('passive-diagnostics-report');

Widget _app({
  required SettingsRole role,
  required Locale locale,
  bool showRoute = true,
}) {
  return MaterialApp(
    theme: buildMirrorLineTheme(Brightness.light),
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('tr')],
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
    home: showRoute
        ? PassiveDiagnosticsRoute(role: role)
        : const Scaffold(body: Text('Disposed')),
  );
}

String _report(WidgetTester tester) {
  final text = tester.widget<Text>(find.byKey(_reportKey));
  return text.data!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (role, locale, roleLine, languageLine, deliveryLine, copy, back)
      in [
        (
          SettingsRole.main,
          'en',
          'Role: Main Phone',
          'Language: English',
          'Forwarding and delivery: Not verified',
          'Copy report',
          'Back',
        ),
        (
          SettingsRole.source,
          'en',
          'Role: Source Phone',
          'Language: English',
          'Forwarding and delivery: Not verified',
          'Copy report',
          'Back',
        ),
        (
          SettingsRole.main,
          'tr',
          'Rol: Ana Telefon',
          'Dil: Türkçe',
          'Aktarım ve teslim: Doğrulanmadı',
          'Raporu kopyala',
          'Geri',
        ),
        (
          SettingsRole.source,
          'tr',
          'Rol: Kaynak Telefon',
          'Dil: Türkçe',
          'Aktarım ve teslim: Doğrulanmadı',
          'Raporu kopyala',
          'Geri',
        ),
      ]) {
    testWidgets('$role $locale renders and copies the visible report', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(_app(role: role, locale: Locale(locale)));
      await tester.pumpAndSettle();
      expect(calls, isEmpty, reason: 'Opening the route must not copy.');
      final rendered = _report(tester);
      expect(rendered, [roleLine, languageLine, deliveryLine].join('\n'));
      expect(find.text(back), findsOneWidget);
      expect(
        tester
            .getRect(find.text(back))
            .overlaps(Offset.zero & const Size(320, 720)),
        isTrue,
      );
      await tester.ensureVisible(find.text(copy));
      await tester.tap(find.text(copy));
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, {'text': rendered});
      expect(tester.takeException(), isNull);
    });
  }

  for (final (locale, copy, success, failure) in [
    ('en', 'Copy report', 'Report copied.', 'Could not copy report.'),
    ('tr', 'Raporu kopyala', 'Rapor kopyalandı.', 'Rapor kopyalanamadı.'),
  ]) {
    testWidgets('$locale suppresses pending copies and retries failures', (
      tester,
    ) async {
      final operations = <Completer<void>>[];
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
          final operation = Completer<void>();
          operations.add(operation);
          await operation.future;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        _app(role: SettingsRole.main, locale: Locale(locale)),
      );
      await tester.pumpAndSettle();
      final rendered = _report(tester);
      expect(copied, isEmpty);
      await tester.ensureVisible(find.text(copy));
      await tester.tap(find.text(copy));
      await tester.pump();
      await tester.tap(find.text(copy), warnIfMissed: false);
      await tester.pump();
      expect(copied, [rendered]);
      operations.single.completeError(PlatformException(code: 'unavailable'));
      await tester.pumpAndSettle();
      expect(find.text(failure), findsOneWidget);
      expect(find.text(success), findsNothing);
      await tester.ensureVisible(find.text(copy));
      await tester.tap(find.text(copy));
      await tester.pump();
      expect(copied, [rendered, rendered]);
      operations.last.complete();
      await tester.pumpAndSettle();
      expect(find.text(success), findsOneWidget);
      expect(find.text(failure), findsNothing);
    });
  }

  testWidgets('pending completion after disposal is harmless', (tester) async {
    final operation = Completer<void>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') await operation.future;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _app(role: SettingsRole.source, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Copy report'));
    await tester.tap(find.text('Copy report'));
    await tester.pump();
    await tester.pumpWidget(
      _app(
        role: SettingsRole.source,
        locale: const Locale('en'),
        showRoute: false,
      ),
    );
    operation.complete();
    await tester.pumpAndSettle();
    expect(find.text('Disposed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('locale change invalidates an earlier copy success', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _app(role: SettingsRole.main, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Copy report'));
    await tester.tap(find.text('Copy report'));
    await tester.pumpAndSettle();
    expect(find.text('Report copied.'), findsOneWidget);
    await tester.pumpWidget(
      _app(role: SettingsRole.main, locale: const Locale('tr')),
    );
    await tester.pumpAndSettle();
    expect(_report(tester).split('\n'), contains('Dil: Türkçe'));
    expect(find.text('Report copied.'), findsNothing);
    expect(find.text('Rapor kopyalandı.'), findsNothing);
  });

  testWidgets('old pending copy cannot report success for a new locale', (
    tester,
  ) async {
    final operation = Completer<void>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') await operation.future;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _app(role: SettingsRole.main, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Copy report'));
    await tester.tap(find.text('Copy report'));
    await tester.pump();
    await tester.pumpWidget(
      _app(role: SettingsRole.main, locale: const Locale('tr')),
    );
    await tester.pump();
    operation.complete();
    await tester.pumpAndSettle();
    expect(_report(tester).split('\n'), contains('Dil: Türkçe'));
    expect(find.text('Report copied.'), findsNothing);
    expect(find.text('Rapor kopyalandı.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
