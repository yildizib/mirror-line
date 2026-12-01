import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/settings/facade/notification_preference_facade.dart';
import 'package:mirrorline/features/settings/ui/main_notification_preferences_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Preferences extends NotificationPreferenceFacade {
  NotificationPreferences value = const NotificationPreferences();
  Future<NotificationPreferences> Function()? onRead;
  Future<bool> Function(NotificationPreferenceKind, bool)? onWrite;

  @override
  Future<NotificationPreferences> read() =>
      onRead?.call() ?? Future.value(value);

  @override
  Future<bool> setEnabled(NotificationPreferenceKind kind, bool enabled) async {
    final saved = await (onWrite?.call(kind, enabled) ?? Future.value(true));
    if (saved) value = value.withEnabled(kind, enabled);
    return saved;
  }
}

void main() {
  Future<void> show(
    WidgetTester tester,
    _Preferences preferences, {
    Locale locale = const Locale('en'),
    PermissionState permission = PermissionState.denied,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationPreferenceFacadeProvider.overrideWithValue(preferences),
          permissionStatusProvider(true).overrideWith(
            (ref) async => {PermissionKind.notifications: permission},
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
          home: const MainNotificationPreferencesRoute(),
        ),
      ),
    );
  }

  for (final locale in ['en', 'tr']) {
    for (final permission in [
      PermissionState.granted,
      PermissionState.denied,
      PermissionState.unknown,
      PermissionState.unavailable,
    ]) {
      testWidgets('permission $permission and details ($locale)', (
        tester,
      ) async {
        await show(
          tester,
          _Preferences(),
          locale: Locale(locale),
          permission: permission,
        );
        await tester.pumpAndSettle();
        final labels = locale == 'en'
            ? ['Granted', 'Denied', 'Unknown', 'Unavailable']
            : [
                'İzin verildi',
                'İzin verilmedi',
                'Bilinmiyor',
                'Kullanılamıyor',
              ];
        final index = [
          PermissionState.granted,
          PermissionState.denied,
          PermissionState.unknown,
          PermissionState.unavailable,
        ].indexOf(permission);
        expect(find.text(labels[index]), findsOneWidget);
        expect(find.byType(SwitchListTile), findsNWidgets(3));
        expect(
          find.text(locale == 'en' ? 'Source Phone' : 'Kaynak Telefon'),
          findsNothing,
        );
        await tester.tap(
          find.text(
            locale == 'en'
                ? 'System permission details'
                : 'Sistem izni ayrıntıları',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RolePermissionsRoute), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(MainNotificationPreferencesRoute), findsOneWidget);
      });
    }
  }

  testWidgets('load failure retries without inventing preferences', (
    tester,
  ) async {
    final pending = Completer<NotificationPreferences>();
    var reads = 0;
    final preferences = _Preferences()
      ..onRead = () {
        reads++;
        return reads == 1
            ? pending.future
            : Future.value(const NotificationPreferences());
      };
    await show(tester, preferences);
    expect(find.text('Loading…'), findsOneWidget);
    pending.completeError(StateError('read failed'));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t load notification preferences.'),
      findsOneWidget,
    );
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    expect(reads, 2);
  });

  testWidgets('pending, failure and retry preserve confirmed preference', (
    tester,
  ) async {
    final pending = Completer<bool>();
    var writes = 0;
    final preferences = _Preferences()
      ..onWrite = (_, _) {
        writes++;
        return writes == 1 ? pending.future : Future.value(true);
      };
    await show(tester, preferences);
    await tester.pumpAndSettle();
    final calls = find.widgetWithText(SwitchListTile, 'Calls');
    await tester.tap(calls);
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(calls).value, isTrue);
    expect(tester.widget<SwitchListTile>(calls).onChanged, isNull);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(calls).value, isTrue);
    expect(
      find.text(
        'Couldn’t save the notification preference. The previous choice is kept.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(calls).value, isFalse);
    expect(writes, 2);
  });

  testWidgets('successful save does not depend on a follow-up read', (
    tester,
  ) async {
    var reads = 0;
    final preferences = _Preferences()
      ..onRead = () {
        reads++;
        if (reads > 1) throw StateError('later read failed');
        return Future.value(const NotificationPreferences());
      };
    await show(tester, preferences);
    await tester.pumpAndSettle();
    final sms = find.widgetWithText(SwitchListTile, 'SMS');
    await tester.tap(sms);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(sms).value, isFalse);
    expect(find.textContaining('Couldn’t save'), findsNothing);
    expect(reads, 1);
  });
}
