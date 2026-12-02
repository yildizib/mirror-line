import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/main_source_devices_route.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/ui_service/source_removal_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class _Account implements AccountSessionFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Removal extends SourceRemovalController {
  _Removal() : super(_Account(), const Stream<int>.empty());
  final device = RegisteredDeviceView(
    displayName: 'Family phone',
    role: RegisteredDeviceRole.source,
    status: RegisteredDeviceStatus.active,
    createdAt: DateTime.utc(2026),
    isCurrentDevice: false,
  );
  Completer<bool>? pending;
  String? password;
  @override
  Future<void> load() async {
    state = SourceRemovalState(devices: [device]);
    notifyListeners();
  }

  @override
  void select(RegisteredDeviceView value) {
    state = SourceRemovalState(devices: [device], selected: value);
    notifyListeners();
  }

  @override
  void cancel() {
    state = SourceRemovalState(devices: [device]);
    notifyListeners();
  }

  @override
  Future<bool> remove(String value) async {
    password = value;
    state = SourceRemovalState(devices: [device], selected: device, busy: true);
    notifyListeners();
    final success = await pending!.future;
    state = success
        ? const SourceRemovalState(devices: [], success: true)
        : SourceRemovalState(devices: [device], selected: device, failed: true);
    notifyListeners();
    return success;
  }
}

void main() {
  for (final language in ['en', 'tr']) {
    testWidgets('Main security hub opens Source management $language', (
      tester,
    ) async {
      final controller = _Removal();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourceRemovalControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const SecurityHubScreen(),
          ),
        ),
      );
      await tester.tap(
        find.text(
          language == 'tr'
              ? 'Kaynak Telefonları yönet'
              : 'Manage Source Phones',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MainSourceDevicesRoute), findsOneWidget);
      expect(find.text('Family phone'), findsOneWidget);
    });
    testWidgets('Main Source removal warning, failure and success $language', (
      tester,
    ) async {
      final tr = language == 'tr';
      final controller = _Removal();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourceRemovalControllerProvider.overrideWith((ref) => controller),
          ],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const MainSourceDevicesRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr ? 'Ayrıntıları gör' : 'View details'));
      await tester.pump();
      expect(
        find.text(
          tr
              ? 'Özellik durumu ve son etkinlik kullanılamıyor.'
              : 'Feature status and last activity are unavailable.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
      );
      await tester.pump();
      expect(
        find.text(
          tr ? 'Kaynak bağlantısını kaldır?' : 'Remove Source connection?',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.pump();
      expect(controller.password, isNull);
      await tester.tap(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
      );
      await tester.pump();
      await tester.tap(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'password');
      await tester.pump();
      controller.pending = Completer<bool>();
      await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
      await tester.pump();
      expect(controller.state.busy, isTrue);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, tr ? 'Vazgeç' : 'Cancel'),
            )
            .onPressed,
        isNull,
      );
      controller.pending!.complete(false);
      await tester.pump();
      expect(
        find.textContaining(
          tr ? 'Bağlantı kaldırılamadı.' : 'Couldn’t remove the connection.',
        ),
        findsOneWidget,
      );
      controller.pending = Completer<bool>();
      await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
      await tester.pump();
      controller.pending!.complete(true);
      await tester.pump();
      expect(find.text('Family phone'), findsNothing);
      expect(
        find.text(
          tr ? 'Kaynak bağlantısı kaldırıldı.' : 'Source connection removed.',
        ),
        findsOneWidget,
      );
    });
  }
}
