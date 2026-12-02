import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  void noop() {}
  final utc = DateTime.utc(2026, 11, 29, 14, 30);
  SessionPresentation session(SessionPresentationStatus status) =>
      SessionPresentation(
        label: 'Günlük Telefon',
        lastLogin: utc,
        status: status,
      );
  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String locale = 'en',
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildMirrorLineTheme(Brightness.light),
      locale: Locale(locale),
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
      home: screen,
    ),
  );

  testWidgets(
    'A10–A14 R03–R07 MS/SS and SS10 states fit bilingual small screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final locale in ['tr', 'en']) {
        for (final screen in <Widget>[
          for (final state in SecurityListState.values) ...[
            ActiveSessionsScreen(
              state: state,
              sessions: state == SecurityListState.populated
                  ? [session(SessionPresentationStatus.current)]
                  : [],
              onSession: (_) {},
              onRetry: noop,
            ),
            SecurityActivityScreen(
              state: state,
              events: state == SecurityListState.populated
                  ? [
                      for (final kind in SecurityActivityKind.values)
                        SecurityActivityPresentation(
                          kind: kind,
                          occurredAt: utc,
                          deviceLabel: 'İş Telefonu',
                        ),
                    ]
                  : [],
              onRetry: noop,
            ),
          ],
          for (final state in SessionPresentationStatus.values)
            SessionDetailScreen(session: session(state), onRevoke: noop),
          SessionDetailScreen(
            session: session(SessionPresentationStatus.active),
            onRevoke: noop,
            failed: true,
          ),
          for (final step in MainReplacementStep.values)
            for (final state in ['default', 'processing', 'failed'])
              MainReplacementScreen(
                step: step,
                onContinue: noop,
                onCancel: noop,
                processing: state == 'processing',
                failed: state == 'failed',
              ),
          MainReplacementScreen(
            step: MainReplacementStep.ready,
            onContinue: noop,
            onCancel: noop,
            returningMain: true,
          ),
          for (final state in ['default', 'processing', 'failed'])
            ReauthenticationScreen(
              onSubmit: (_) {},
              onCancel: noop,
              processing: state == 'processing',
              failed: state == 'failed',
            ),
          for (final role in SettingsRole.values) ...[
            RoleSettingsScreen(role: role, onOpen: (_) {}),
            SafeDiagnosticsScreen(
              role: role,
              features: const {
                SourceCapability.calls: ApprovedStatus.unavailable,
              },
              onCopy: noop,
            ),
            SignOutConfirmationScreen(
              role: role,
              onConfirm: noop,
              onCancel: noop,
            ),
          ],
          NotificationPreferencesScreen(
            calls: true,
            sms: false,
            apps: true,
            permission: PermissionPresentation.denied,
            onChanged: (_, _) {},
            onSettings: noop,
          ),
          PrivacyAppearanceScreen(hidePreviews: true, onHidePreviews: (_) {}),
          for (final days in [7, 30, 90, 180])
            HistorySettingsScreen(
              days: days,
              summary: 'Yerel geçmiş',
              onDaysChanged: (_) {},
              onClear: noop,
            ),
          AccountSecuritySettingsScreen(
            email: 'verified@example.test',
            verified: true,
            onSessions: noop,
            onActivity: noop,
            onPassword: noop,
            onReplaceMain: noop,
          ),
          for (final language in ['tr', 'en'])
            LanguageSettingsScreen(language: language, onChanged: (_) {}),
          for (final state in UpdatePresentation.values)
            UpdateStatusScreen(
              installedVersion: '0.4.0',
              availableVersion: '0.5.0',
              state: state,
              onRetry: noop,
              onUpdate: noop,
              onLater: (_) {},
            ),
          for (final dismissed in [false, true])
            ApprovedPage(
              title: 'A10',
              children: [
                OptionalUpdateBanner(
                  version: '0.5.0',
                  onUpdate: noop,
                  onLater: (_) {},
                  dismissed: dismissed,
                ),
              ],
            ),
          ReliabilitySettingsScreen(
            battery: PermissionPresentation.recommended,
            autoStart: PermissionPresentation.unavailable,
            onOpen: (_) {},
          ),
          for (final state in KeySecurityPresentation.values)
            KeysSyncSecurityScreen(
              state: state,
              onRotate: noop,
              onRecover: noop,
              lastRotation: utc,
            ),
        ]) {
          await show(tester, screen, locale: locale);
          expect(
            tester.takeException(),
            isNull,
            reason: '$locale ${screen.runtimeType}',
          );
        }
      }
    },
  );

  testWidgets('role settings contain only applicable destinations', (
    tester,
  ) async {
    await show(
      tester,
      RoleSettingsScreen(role: SettingsRole.main, onOpen: (_) {}),
    );
    expect(find.text('Android permissions'), findsNothing);
    expect(find.text('Selected apps'), findsNothing);
    expect(find.text('Battery and auto-start'), findsNothing);
    expect(find.text('Account and security'), findsOneWidget);
    await show(
      tester,
      RoleSettingsScreen(role: SettingsRole.source, onOpen: (_) {}),
    );
    expect(find.text('Android permissions'), findsOneWidget);
    expect(find.text('Account and security'), findsNothing);
    expect(find.text('Replace Main Phone'), findsNothing);
  });

  testWidgets('availability and back are localized, accessible and role-aware', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();

    for (final locale in ['tr', 'en']) {
      for (final role in SettingsRole.values) {
        final opened = <SettingsDestination>[];
        var backCount = 0;
        await show(
          tester,
          RoleSettingsScreen(
            role: role,
            availableDestinations: const {SettingsDestination.language},
            onOpen: opened.add,
            onBack: () => backCount++,
          ),
          locale: locale,
        );
        final language = locale == 'tr' ? 'Dil' : 'Language';
        final disabled = role == SettingsRole.source
            ? (locale == 'tr' ? 'Bağlantıyı kaldır' : 'Remove connection')
            : (locale == 'tr' ? 'Hesap ve güvenlik' : 'Account and security');
        final genericUnavailable = locale == 'tr'
            ? 'Bu sürümde kullanılamıyor.'
            : 'Unavailable in this version.';
        final unavailable = role == SettingsRole.source
            ? (locale == 'tr'
                  ? 'Doğrulanmış yetkilendirme desteklenene kadar kullanılamıyor.'
                  : 'Unavailable until verified authorization is supported.')
            : genericUnavailable;
        final disabledRow = find.widgetWithText(ListTile, disabled);
        await tester.ensureVisible(disabledRow);
        await tester.pumpAndSettle();
        final tile = tester.widget<ListTile>(disabledRow);
        expect(tile.enabled, isFalse);
        expect(tile.onTap, isNull);
        expect(tile.trailing, isNull);
        expect(
          find.descendant(of: disabledRow, matching: find.text(unavailable)),
          findsOneWidget,
        );
        final node = tester.getSemantics(disabledRow);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
        expect(node.label, contains(disabled));
        expect(node.label, contains(unavailable));
        await tester.tap(disabledRow);
        expect(opened, isEmpty);

        if (role == SettingsRole.source) {
          for (final title
              in locale == 'tr'
                  ? ['Pil ve otomatik başlatma', 'Seçili uygulamalar']
                  : ['Battery and auto-start', 'Selected apps']) {
            final row = find.widgetWithText(ListTile, title);
            await tester.ensureVisible(row);
            await tester.pumpAndSettle();
            expect(
              find.descendant(of: row, matching: find.text(genericUnavailable)),
              findsOneWidget,
            );
            final rowTile = tester.widget<ListTile>(row);
            expect(rowTile.enabled, isFalse);
            expect(rowTile.onTap, isNull);
            expect(rowTile.trailing, isNull);
            expect(tester.takeException(), isNull);
          }
        }

        final enabledRow = find.widgetWithText(ListTile, language);
        await tester.ensureVisible(enabledRow);
        await tester.pumpAndSettle();
        expect(tester.widget<ListTile>(enabledRow).enabled, isTrue);
        expect(
          find.descendant(
            of: enabledRow,
            matching: find.byIcon(Icons.chevron_right),
          ),
          findsOneWidget,
        );
        await tester.tap(enabledRow);
        expect(opened, [SettingsDestination.language]);
        final back = find.text(locale == 'tr' ? 'Geri' : 'Back');
        await tester.ensureVisible(back);
        await tester.tap(back);
        expect(backCount, 1);
        expect(tester.takeException(), isNull);
      }
    }
    semantics.dispose();
  });

  testWidgets(
    'history clear requires explicit confirmation and cancel is safe',
    (tester) async {
      var cleared = 0;
      await show(
        tester,
        HistorySettingsScreen(
          days: 30,
          summary: 'Local history',
          onDaysChanged: (_) {},
          onClear: () => cleared++,
        ),
      );
      await tester.ensureVisible(find.text('Clear received notifications'));
      await tester.tap(find.text('Clear received notifications'));
      await tester.pumpAndSettle();
      expect(cleared, 0);
      expect(find.text('Clear received notifications?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cleared, 0);
      await tester.tap(find.text('Clear received notifications'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(cleared, 1);
    },
  );

  testWidgets(
    'A13 current session revoke warns about sign-out and requires confirmation',
    (tester) async {
      var revoked = 0;
      await show(
        tester,
        SessionDetailScreen(
          session: session(SessionPresentationStatus.current),
          onRevoke: () => revoked++,
        ),
      );
      await tester.ensureVisible(find.text('Revoke session'));
      await tester.tap(find.text('Revoke session'));
      await tester.pumpAndSettle();
      expect(revoked, 0);
      expect(
        find.text('You will be signed out on this phone.'),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Revoke session').last,
      );
      await tester.pumpAndSettle();
      expect(revoked, 1);
      await show(
        tester,
        SessionDetailScreen(
          session: session(SessionPresentationStatus.revoked),
          onRevoke: noop,
        ),
      );
      expect(find.text('Revoke session'), findsNothing);
    },
  );

  testWidgets(
    'updates defer only offered version; missing version cannot open or defer',
    (tester) async {
      String? deferred;
      await show(
        tester,
        UpdateStatusScreen(
          installedVersion: '0.4.0',
          availableVersion: '0.5.0',
          state: UpdatePresentation.available,
          onRetry: noop,
          onUpdate: noop,
          onLater: (value) => deferred = value,
        ),
      );
      await tester.ensureVisible(find.text('Later'));
      await tester.tap(find.text('Later'));
      expect(deferred, '0.5.0');
      await show(
        tester,
        UpdateStatusScreen(
          installedVersion: '0.4.0',
          state: UpdatePresentation.available,
          onRetry: noop,
          onUpdate: noop,
          onLater: (_) => fail('No version supplied'),
        ),
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Later'))
            .onPressed,
        isNull,
      );
      expect(find.text('Installed version: 0.4.0'), findsOneWidget);
    },
  );

  testWidgets(
    'security date is local presentation; key recovery cannot claim unavailable work',
    (tester) async {
      await show(
        tester,
        SessionDetailScreen(
          session: session(SessionPresentationStatus.active),
          onRevoke: noop,
        ),
      );
      final context = tester.element(find.byType(SessionDetailScreen));
      expect(find.text(localActivityTime(context, utc)), findsOneWidget);
      expect(utc.isUtc, true);
      await show(
        tester,
        KeysSyncSecurityScreen(
          state: KeySecurityPresentation.recoveryRequired,
          actionAvailable: false,
          onRotate: () => fail('Unavailable'),
          onRecover: () => fail('Unavailable'),
        ),
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        find.text('This action is currently unavailable.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'reauthentication retains password on failure, blocks empty and busy submission',
    (tester) async {
      String? submitted;
      Widget screen({bool failed = false, bool busy = false}) =>
          ReauthenticationScreen(
            onSubmit: (value) => submitted = value,
            onCancel: noop,
            failed: failed,
            processing: busy,
          );
      await show(tester, screen());
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'private-password');
      await show(tester, screen(failed: true));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'private-password',
      );
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      expect(submitted, 'private-password');
      await show(tester, screen(busy: true));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
}
