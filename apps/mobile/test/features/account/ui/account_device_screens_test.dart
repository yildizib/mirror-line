import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_device_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  final device = RegisteredDeviceView(
    displayName: null,
    role: RegisteredDeviceRole.main,
    status: RegisteredDeviceStatus.active,
    createdAt: DateTime.utc(2025, 1, 2),
    isCurrentDevice: true,
  );

  Widget app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
    theme: buildMirrorLineTheme(Brightness.light),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(320, 640),
        textScaler: TextScaler.linear(2),
      ),
      child: child,
    ),
  );

  for (final language in ['en', 'tr']) {
    testWidgets('retired registration is labeled ($language)', (tester) async {
      final retired = RegisteredDeviceView(
        displayName: null,
        role: RegisteredDeviceRole.unknown,
        status: RegisteredDeviceStatus.retired,
        createdAt: DateTime.utc(2025, 1, 2),
        isCurrentDevice: false,
      );
      final label = language == 'tr'
          ? 'Kayıt durumu: Kayıttan çıkarıldı'
          : 'Registration status: Retired';
      await tester.pumpWidget(
        app(
          RegisteredDevicesScreen(
            devices: [retired],
            loading: false,
            onRetry: () {},
            onBack: () {},
            onOpen: (_) {},
          ),
          locale: Locale(language),
        ),
      );
      expect(find.text(label), findsOneWidget);
      await tester.pumpWidget(
        app(
          RegisteredDeviceDetailScreen(device: retired, onBack: () {}),
          locale: Locale(language),
        ),
      );
      expect(find.text(label), findsOneWidget);
    });

    testWidgets('list and detail are accessible at large text ($language)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      RegisteredDeviceView? opened;
      var backs = 0;
      await tester.pumpWidget(
        app(
          RegisteredDevicesScreen(
            devices: [device],
            loading: false,
            onRetry: () {},
            onBack: () => backs++,
            onOpen: (value) => opened = value,
          ),
          locale: Locale(language),
        ),
      );
      expect(find.text(language == 'tr' ? 'Telefon' : 'Phone'), findsOneWidget);
      expect(
        find.textContaining(
          language == 'tr' ? 'Kayıt durumu' : 'Registration status',
        ),
        findsWidgets,
      );
      await tester.scrollUntilVisible(
        find.text(language == 'tr' ? 'Ayrıntıları gör' : 'View details'),
        200,
      );
      await tester.tap(
        find.text(language == 'tr' ? 'Ayrıntıları gör' : 'View details'),
      );
      expect(opened, same(device));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        app(
          RegisteredDeviceDetailScreen(device: device, onBack: () => backs++),
          locale: Locale(language),
        ),
      );
      expect(
        find.textContaining(
          language == 'tr' ? 'şu anda bağlı' : 'current connection',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(language == 'tr' ? 'Geri' : 'Back'));
      expect(backs, 1);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('device actions include their visible metadata in semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final other = RegisteredDeviceView(
      displayName: 'Work phone',
      role: RegisteredDeviceRole.source,
      status: RegisteredDeviceStatus.retired,
      createdAt: DateTime.utc(2024, 2, 3),
      isCurrentDevice: false,
    );
    await tester.pumpWidget(
      app(
        RegisteredDevicesScreen(
          devices: [device, other],
          loading: false,
          onRetry: () {},
          onBack: () {},
          onOpen: (_) {},
        ),
      ),
    );
    final first = tester.getSemantics(find.text('Phone'));
    final second = tester.getSemantics(find.text('Work phone'));
    expect(first.getSemanticsData().label, contains('Phone'));
    expect(first.getSemanticsData().label, contains('Main phone'));
    expect(
      first.getSemanticsData().label,
      contains('Registration status: Active'),
    );
    expect(first.getSemanticsData().label, contains('This device'));
    expect(first.getSemanticsData().label, contains('Registered:'));
    expect(first.getSemanticsData().label, contains('View details'));
    expect(second.getSemanticsData().label, contains('Work phone'));
    expect(second.getSemanticsData().label, contains('Source phone'));
    expect(
      second.getSemanticsData().label,
      contains('Registration status: Retired'),
    );
    expect(second.getSemanticsData().label, contains('Registered:'));
    expect(second.getSemanticsData().label, contains('View details'));
    expect(second.getSemanticsData().label, isNot(contains('This device')));
    expect(first.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(second.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(first.id, isNot(second.id));
    semantics.dispose();
  });

  testWidgets('loading, failure, retry and empty are distinct', (tester) async {
    var retries = 0;
    Widget screen({
      required bool loading,
      List<RegisteredDeviceView>? devices,
    }) => app(
      RegisteredDevicesScreen(
        devices: devices,
        loading: loading,
        onRetry: () => retries++,
        onBack: () {},
        onOpen: (_) {},
      ),
    );
    await tester.pumpWidget(screen(loading: true));
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    await tester.pumpWidget(screen(loading: false));
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
    await tester.pumpWidget(screen(loading: false, devices: []));
    expect(find.text('No registered devices.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
