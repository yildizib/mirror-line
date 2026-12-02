import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('attention stays truthful during refresh in $locale', (
      tester,
    ) async {
      Completer<Map<SourcePermission, PermissionState>>? pending;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePermissionStatusProvider.overrideWith(
              (ref) async => pending == null
                  ? _permissions(PermissionState.denied)
                  : pending.future,
            ),
            sourceMainNameProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SourceStatusRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openAttention(tester, locale);
      pending = Completer<Map<SourcePermission, PermissionState>>();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      final tr = locale.languageCode == 'tr';
      expect(
        find.text(tr ? 'İzinler kontrol ediliyor…' : 'Checking permissions…'),
        findsOneWidget,
      );
      expect(
        find.text(
          tr
              ? 'Şu anda bilinen eksik izin yok.'
              : 'No known denied permissions right now.',
        ),
        findsNothing,
      );
      pending.complete(_permissions(PermissionState.granted));
      await tester.pumpAndSettle();
      expect(
        find.text(tr ? 'İzin durumu' : 'Permission status'),
        findsOneWidget,
      );
      expect(
        find.text(
          tr
              ? 'Şu anda bilinen eksik izin yok.'
              : 'No known denied permissions right now.',
        ),
        findsOneWidget,
      );
      expect(find.text(tr ? 'Ayarları aç' : 'Open Settings'), findsNothing);
    });

    testWidgets('denied listener action and failure feedback in $locale', (
      tester,
    ) async {
      var opens = 0;
      await _pumpRoute(tester, locale, PermissionState.denied, () async {
        opens++;
        return SettingsActionResult.failed;
      });
      await _openAttention(tester, locale);
      final row = _appsRow(tester, locale);
      expect(
        find.text(
          locale.languageCode == 'tr' ? 'İzin verilmedi' : 'Permission denied',
        ),
        findsOneWidget,
      );
      expect(
        row.description,
        locale.languageCode == 'tr'
            ? 'Bildirim erişimi kapalı. Ayarlar üzerinden açabilirsiniz.'
            : 'Notification access is off. You can enable it in Settings.',
      );
      expect(row.action, isNotNull);
      await tester.ensureVisible(find.text(row.action!));
      await tester.tap(
        find.descendant(
          of: find.byWidget(row),
          matching: find.text(row.action!),
        ),
      );
      await tester.pump();
      expect(opens, 1);
      expect(
        find.text(
          locale.languageCode == 'tr'
              ? 'Ayarlar açılamadı. Tekrar dene.'
              : 'Could not open Settings. Try again.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('listener action uses notification access settings', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('io.github.yildizib.mirrorline/telephony');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return true;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePermissionStatusProvider.overrideWith(
            (ref) async => _permissions(PermissionState.denied),
          ),
          sourceMainNameProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SourceStatusRoute(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openAttention(tester, const Locale('en'));
    final row = _appsRow(tester, const Locale('en'));
    await tester.ensureVisible(find.byWidget(row));
    await tester.tap(
      find.descendant(of: find.byWidget(row), matching: find.text(row.action!)),
    );
    await tester.pump();
    expect(methods, ['openNotificationListenerSettings']);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final state in [PermissionState.unknown, PermissionState.unavailable]) {
    testWidgets('$state remains neutral with no broken settings action', (
      tester,
    ) async {
      await _pumpRoute(tester, const Locale('en'), state, () async {
        fail('Unknown or unavailable access must not open settings');
      });
      expect(find.text('Some statuses are unknown'), findsOneWidget);
      expect(find.text('Some features need setup'), findsNothing);
      expect(find.text('Review missing features'), findsNothing);
      expect(
        find.text(
          state == PermissionState.unknown
              ? 'Permission status unknown'
              : 'Unavailable',
        ),
        findsOneWidget,
      );
      expect(find.text('Forwarding status unknown.'), findsOneWidget);
      if (state == PermissionState.unknown) {
        expect(find.text('Retry'), findsOneWidget);
      }
    });
  }

  testWidgets('granted access does not claim forwarding is active', (
    tester,
  ) async {
    await _pumpRoute(
      tester,
      const Locale('en'),
      PermissionState.granted,
      () async {
        fail('Granted access must not open settings');
      },
    );
    final row = _appsRow(tester, const Locale('en'));
    expect(
      row.description,
      'Notification access granted; forwarding status unknown.',
    );
    expect(find.text('Permission granted'), findsNWidgets(5));
    expect(find.text('Source protection is active'), findsNothing);
    expect(find.text('Review missing features'), findsNothing);
    expect(find.text('Forwarding status unknown.'), findsOneWidget);
  });

  testWidgets('iOS unavailable access has no settings action', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _pumpRoute(
      tester,
      const Locale('en'),
      PermissionState.unavailable,
      () async {
        fail('iOS must not open listener settings');
      },
    );
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Review missing features'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('resuming refreshes listener access', (tester) async {
    var state = PermissionState.denied;
    var reads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePermissionStatusProvider.overrideWith((ref) async {
            reads++;
            return _permissions(state);
          }),
          sourceMainNameProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SourceStatusRoute(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Permission denied'), findsOneWidget);
    state = PermissionState.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(
      _appsRow(tester, const Locale('en')).description,
      'Notification access granted; forwarding status unknown.',
    );
  });
}

Map<SourcePermission, PermissionState> _permissions(PermissionState apps) => {
  for (final permission in SourcePermission.values)
    permission: permission == SourcePermission.apps
        ? apps
        : PermissionState.granted,
};

Future<void> _pumpRoute(
  WidgetTester tester,
  Locale locale,
  PermissionState state,
  Future<SettingsActionResult> Function() open,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sourcePermissionStatusProvider.overrideWith(
          (ref) async => _permissions(state),
        ),
        sourceMainNameProvider.overrideWith((ref) async => null),
        sourceNotificationAccessActionProvider.overrideWithValue(open),
      ],
      child: MaterialApp(
        theme: buildMirrorLineTheme(Brightness.light),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SourceStatusRoute(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openAttention(WidgetTester tester, Locale locale) async {
  await tester.tap(
    find.text(
      locale.languageCode == 'tr'
          ? 'Eksik özellikleri gör'
          : 'Review missing features',
    ),
  );
  await tester.pumpAndSettle();
}

ApprovedRow _appsRow(WidgetTester tester, Locale locale) =>
    tester.widget<ApprovedRow>(
      find.byWidgetPredicate(
        (widget) =>
            widget is ApprovedRow &&
            widget.title ==
                (locale.languageCode == 'tr'
                    ? 'Uygulama bildirimleri'
                    : 'App notifications'),
      ),
    );
