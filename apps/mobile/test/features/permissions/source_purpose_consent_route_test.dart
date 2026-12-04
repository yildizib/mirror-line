import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/permissions/ui_service/source_sms_transport_controller.dart';
import 'package:mirrorline/features/permissions/ui_service/source_call_transport_controller.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';

class _ChangingTransport implements SourceSmsTransportService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  final changes = StreamController<void>.broadcast(sync: true);
  SourceSmsTransport value = SourceSmsTransport.server;
  Completer<SourceSmsTransport>? next;
  @override
  Stream<void> get sessionChanges => changes.stream;
  @override
  Future<SourceSmsTransport> read() => next?.future ?? Future.value(value);
  @override
  Future<void> select(SourceSmsTransport value) async => this.value = value;
}

void main() {
  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('unconfirmed outcome is localized and live in $locale', (
      tester,
    ) async {
      final consent = SourcePurposeConsentService((_) async => null);
      final warning = StreamController<bool>.broadcast();
      addTearDown(consent.dispose);
      addTearDown(warning.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePurposeConsentServiceProvider.overrideWithValue(consent),
            permissionStatusProvider(false).overrideWith((ref) async => {}),
            sourceSmsTransportControllerProvider.overrideWith(
              (ref) async => SourceSmsTransport.server,
            ),
            sourceSmsOutcomeUnconfirmedProvider.overrideWith(
              (ref) => warning.stream,
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('tr')],
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      warning.add(true);
      await tester.pumpAndSettle();
      final message = locale.languageCode == 'tr'
          ? 'Bir SMS aktarımının sonucu doğrulanamadı.'
          : 'An SMS forwarding result could not be confirmed.';
      expect(find.text(message), findsOneWidget);
      final semantics = tester.widget<Semantics>(
        find
            .ancestor(of: find.text(message), matching: find.byType(Semantics))
            .first,
      );
      expect(semantics.properties.liveRegion, isTrue);
      expect(find.textContaining('private SMS body'), findsNothing);
      warning.add(false);
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    });
    testWidgets('pre-record warning is localized and live in $locale', (
      tester,
    ) async {
      final consent = SourcePurposeConsentService((_) async => null);
      final warning = StreamController<bool>.broadcast();
      addTearDown(consent.dispose);
      addTearDown(warning.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePurposeConsentServiceProvider.overrideWithValue(consent),
            permissionStatusProvider(false).overrideWith((ref) async => {}),
            sourceSmsTransportControllerProvider.overrideWith(
              (ref) async => SourceSmsTransport.server,
            ),
            sourceSmsPreRecordWarningProvider.overrideWith(
              (ref) => warning.stream,
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('tr')],
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      warning.add(true);
      await tester.pumpAndSettle();
      final message = locale.languageCode == 'tr'
          ? 'En az bir gelen SMS sunucu üzerinden aktarım için kaydedilemedi. Sunucu SMS aktarım yolu seçimini ve onayını kontrol edin; gerekirse gönderenden yeniden göndermesini isteyin.'
          : 'At least one incoming SMS could not be recorded for server forwarding. Check the current server SMS transport and consent; ask the sender to resend if needed.';
      expect(find.text(message), findsOneWidget);
      final semantics = tester.widget<Semantics>(
        find
            .ancestor(of: find.text(message), matching: find.byType(Semantics))
            .first,
      );
      expect(semantics.properties.liveRegion, isTrue);
      expect(find.textContaining('private SMS body'), findsNothing);
      warning.add(false);
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    });
  }

  testWidgets('call transport is explicit and does not grant call consent', (
    tester,
  ) async {
    SourceCallTransport? selection;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    )..foreground(true);
    addTearDown(consent.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          permissionStatusProvider(false).overrideWith((ref) async => {}),
          sourceCallTransportControllerProvider.overrideWith(
            (ref) async => selection,
          ),
          sourceCallTransportSelectionProvider.overrideWith(
            (ref) => (value) async {
              selection = value;
              ref.invalidate(sourceCallTransportControllerProvider);
            },
          ),
        ],
        child: const MaterialApp(home: RolePermissionsRoute(isMain: false)),
      ),
    );
    await tester.pumpAndSettle();
    final server = find.text('Forward calls through server');
    await tester.ensureVisible(server);
    await tester.tap(server);
    await tester.pumpAndSettle();
    expect(selection, SourceCallTransport.server);
    expect(consent.granted(SourcePurpose.callObservation), isFalse);
    expect(
      find.textContaining(
        'Call status and caller information updates are not yet forwarded',
      ),
      findsOneWidget,
    );
  });

  testWidgets('SMS choice is separate from consent and handles write failure', (
    tester,
  ) async {
    var selection = SourceSmsTransport.legacy;
    var fail = false;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('u', 's', 'm', 'session'),
    )..foreground(true);
    addTearDown(consent.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          permissionStatusProvider(false).overrideWith((ref) async => {}),
          sourceSmsTransportControllerProvider.overrideWith(
            (ref) async => selection,
          ),
          sourceSmsTransportSelectionProvider.overrideWith(
            (ref) => (value) async {
              if (fail) throw StateError('failed');
              selection = value;
              ref.invalidate(sourceSmsTransportControllerProvider);
            },
          ),
        ],
        child: const MaterialApp(home: RolePermissionsRoute(isMain: false)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Server'));
    await tester.tap(find.text('Server'));
    await tester.pumpAndSettle();
    expect(selection, SourceSmsTransport.server);
    expect(consent.granted(SourcePurpose.smsObservation), isFalse);
    expect(
      find.text(
        'Server SMS forwarding is blocked without consent while the app is open.',
      ),
      findsOneWidget,
    );
    fail = true;
    await tester.ensureVisible(find.text('Local connection'));
    await tester.tap(find.text('Local connection'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save SMS selection. Refresh status.'),
      findsOneWidget,
    );
    expect(find.text('Local connection'), findsNothing);
  });

  testWidgets('unavailable SMS selection never shows a confirmed choice', (
    tester,
  ) async {
    final loading = Completer<SourceSmsTransport>();
    final consent = SourcePurposeConsentService((_) async => null);
    addTearDown(consent.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          permissionStatusProvider(false).overrideWith((ref) async => {}),
          sourceSmsTransportControllerProvider.overrideWith(
            (ref) => loading.future,
          ),
        ],
        child: const MaterialApp(home: RolePermissionsRoute(isMain: false)),
      ),
    );
    expect(find.text('Loading selection…'), findsOneWidget);
    expect(find.text('Local connection'), findsNothing);
    loading.completeError(StateError('unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('SMS selection unavailable.'), findsOneWidget);
    expect(find.text('Local connection'), findsNothing);
    expect(find.text('Server'), findsNothing);
  });

  testWidgets('session change clears prior owner selection', (tester) async {
    final transport = _ChangingTransport();
    addTearDown(transport.changes.close);
    final consent = SourcePurposeConsentService((_) async => null);
    addTearDown(consent.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourceSmsTransportServiceProvider.overrideWithValue(transport),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          permissionStatusProvider(false).overrideWith((ref) async => {}),
        ],
        child: const MaterialApp(home: RolePermissionsRoute(isMain: false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Server'), findsOneWidget);
    transport.next = Completer<SourceSmsTransport>();
    transport.changes.add(null);
    await tester.pump();
    await tester.pump();
    expect(find.text('Loading selection…'), findsOneWidget);
    expect(find.text('Server'), findsNothing);
    transport.next!.completeError(StateError('session unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('SMS selection unavailable.'), findsOneWidget);
    expect(find.text('Server'), findsNothing);
  });

  for (final language in ['en', 'tr']) {
    for (final target in SourceSmsTransport.values) {
      testWidgets('unselected SMS transport offers $target ($language)', (
        tester,
      ) async {
        SourceSmsTransport? selection;
        final consent = SourcePurposeConsentService((_) async => null);
        addTearDown(consent.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sourcePurposeConsentServiceProvider.overrideWithValue(consent),
              permissionStatusProvider(false).overrideWith((ref) async => {}),
              sourceSmsTransportControllerProvider.overrideWith(
                (ref) async => selection,
              ),
              sourceSmsTransportSelectionProvider.overrideWith(
                (ref) => (value) async {
                  selection = value;
                  ref.invalidate(sourceSmsTransportControllerProvider);
                },
              ),
            ],
            child: MaterialApp(
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('tr')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const RolePermissionsRoute(isMain: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final message = language == 'tr'
            ? 'SMS aktarım yolu seçilmedi. Seçim yapılana kadar aktarım durur.'
            : 'No SMS transport selected. Forwarding is paused until you choose one.';
        expect(find.text(message), findsOneWidget);
        final legacy = find.text(
          language == 'tr' ? 'Yerel bağlantı' : 'Local connection',
        );
        final server = find.text(language == 'tr' ? 'Sunucu' : 'Server');
        expect(legacy, findsOneWidget);
        expect(server, findsOneWidget);
        final choice = target == SourceSmsTransport.legacy ? legacy : server;
        await tester.ensureVisible(choice);
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(selection, target);
        expect(find.text(message), findsNothing);
      });
    }
  }

  for (final language in ['en', 'tr']) {
    testWidgets('Source explicit consent and unavailable state ($language)', (
      tester,
    ) async {
      var available = true;
      final service = SourcePurposeConsentService(
        (_) async =>
            available ? const PurposeScope('u', 's', 'm', 'fingerprint') : null,
      )..foreground(true);
      addTearDown(service.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourcePurposeConsentServiceProvider.overrideWithValue(service),
            permissionStatusProvider(false).overrideWith((ref) async => {}),
          ],
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('tr')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const RolePermissionsRoute(isMain: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'tr'
              ? 'Onaylar yalnızca uygulama açıkken geçerlidir. Aktarım yolu seçimi onay vermez.'
              : 'Consent lasts only while the app is in the foreground. Choosing a transport does not grant consent.',
        ),
        findsOneWidget,
      );
      final grant = find.text(language == 'tr' ? 'Onay ver' : 'Grant consent');
      await tester.ensureVisible(grant.first);
      await tester.tap(grant.first);
      await tester.pumpAndSettle();
      expect(service.granted(SourcePurpose.callObservation), true);
      expect(service.granted(SourcePurpose.smsObservation), false);
      final withdraw = find.text(
        language == 'tr' ? 'Onayı geri çek' : 'Withdraw consent',
      );
      await tester.tap(withdraw);
      await tester.pumpAndSettle();
      expect(service.granted(SourcePurpose.callObservation), false);
      available = false;
      await tester.tap(grant.first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          language == 'tr'
              ? 'Onay şu anda kullanılamıyor. İzinleri, bağlantıyı ve güveni kontrol et.'
              : 'Consent is unavailable. Check permissions, connection and trust.',
        ),
        findsOneWidget,
      );
    });
  }
}
