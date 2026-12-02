import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:mirrorline/shared/widgets/approved_feedback.dart';

void main() {
  Widget app(Widget child) => MaterialApp(
    theme: buildMirrorLineTheme(Brightness.light),
    locale: const Locale('en'),
    supportedLocales: const [Locale('en'), Locale('tr')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    home: child,
  );

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  for (final role in SettingsRole.values) {
    final id = role == SettingsRole.main ? 'MS01' : 'SS01';
    testWidgets('$id default role settings destinations navigate', (
      tester,
    ) async {
      SettingsDestination? selected;
      await tester.pumpWidget(
        app(
          RoleSettingsScreen(role: role, onOpen: (value) => selected = value),
        ),
      );
      final rows = role == SettingsRole.main
          ? {
              'Account and security': SettingsDestination.account,
              'Notification preferences': SettingsDestination.notifications,
              'Privacy and appearance': SettingsDestination.privacy,
              'Language': SettingsDestination.language,
              'Storage and history': SettingsDestination.history,
              'Check for updates': SettingsDestination.updates,
              'Advanced diagnostics': SettingsDestination.diagnostics,
              'Keys and sync security': SettingsDestination.security,
              'Sign out': SettingsDestination.signOut,
            }
          : {
              'Main information': SettingsDestination.mainInformation,
              'Android permissions': SettingsDestination.permissions,
              'Battery and auto-start': SettingsDestination.reliability,
              'Selected apps': SettingsDestination.selectedApps,
              'Storage and history': SettingsDestination.history,
              'Language': SettingsDestination.language,
              'Check for updates': SettingsDestination.updates,
              'Advanced diagnostics': SettingsDestination.diagnostics,
              'Remove connection': SettingsDestination.removeConnection,
              'Sign out': SettingsDestination.signOut,
            };
      for (final entry in rows.entries) {
        expect(find.text(entry.key), findsOneWidget);
        await tap(tester, entry.key);
        expect(selected, entry.value);
      }
    });
  }

  testWidgets('MS02 default notification toggles and permission', (
    tester,
  ) async {
    SourceCapability? changed;
    bool? value;
    var opened = 0;
    await tester.pumpWidget(
      app(
        NotificationPreferencesScreen(
          calls: true,
          sms: false,
          apps: true,
          permission: PermissionPresentation.denied,
          onChanged: (capability, enabled) {
            changed = capability;
            value = enabled;
          },
          onSettings: () => opened++,
        ),
      ),
    );
    expect(find.text('Disabled'), findsOneWidget);
    expect(find.text('Call monitoring'), findsOneWidget);
    expect(find.text('SMS viewing and replies'), findsOneWidget);
    expect(find.text('App notifications'), findsOneWidget);
    await tap(tester, 'SMS viewing and replies');
    expect(changed, SourceCapability.sms);
    expect(value, isTrue);
    await tap(tester, 'Open Settings');
    expect(opened, 1);
  });

  testWidgets('MS03 default preview and appearance', (tester) async {
    bool? changed;
    await tester.pumpWidget(
      app(
        PrivacyAppearanceScreen(
          hidePreviews: false,
          onHidePreviews: (value) => changed = value,
        ),
      ),
    );
    expect(find.text('Light theme'), findsOneWidget);
    await tap(tester, 'Hide previews');
    expect(changed, isTrue);
  });

  testWidgets('MS04 SS04 default history clear confirmation', (tester) async {
    int? days;
    var clears = 0;
    await tester.pumpWidget(
      app(
        HistorySettingsScreen(
          days: 30,
          summary: 'Local storage: 42 MB',
          onDaysChanged: (value) => days = value,
          onClear: () => clears++,
        ),
      ),
    );
    expect(find.text('Local storage: 42 MB'), findsOneWidget);
    await tap(tester, '90 days');
    expect(days, 90);
    await tap(tester, 'Clear received notifications');
    expect(find.text('Clear received notifications?'), findsOneWidget);
    expect(
      find.text(
        'Only received app notifications for this account and device will be deleted. Earlier local records, other accounts’ history and pairing are kept.',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Cancel');
    expect(clears, 0);
    await tap(tester, 'Clear received notifications');
    await tap(tester, 'Clear');
    expect(clears, 1);
  });

  testWidgets('MS05 default account security actions', (tester) async {
    var action = '';
    await tester.pumpWidget(
      app(
        AccountSecuritySettingsScreen(
          email: 'verified@example.test',
          verified: true,
          onSessions: () => action = 'sessions',
          onActivity: () => action = 'activity',
          onPassword: () => action = 'password',
          onReplaceMain: () => action = 'replace',
        ),
      ),
    );
    expect(find.text('verified@example.test'), findsOneWidget);
    expect(find.text('Email verified.'), findsOneWidget);
    for (final entry in {
      'Active sessions': 'sessions',
      'Security activity': 'activity',
      'Change password': 'password',
      'Replace Main Phone': 'replace',
    }.entries) {
      await tap(tester, entry.key);
      expect(action, entry.value);
    }
  });

  testWidgets('MS06 SS05 default language selection', (tester) async {
    String? selected;
    await tester.pumpWidget(
      app(
        LanguageSettingsScreen(
          language: 'en',
          onChanged: (value) => selected = value,
        ),
      ),
    );
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'English'))
          .selected,
      isTrue,
    );
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Türkçe')).selected,
      isFalse,
    );
    await tap(tester, 'Türkçe');
    expect(selected, 'tr');
  });

  testWidgets('MS07 SS06 default update presentations and actions', (
    tester,
  ) async {
    var retry = 0;
    var update = 0;
    String? later;
    for (final state in UpdatePresentation.values) {
      await tester.pumpWidget(
        app(
          UpdateStatusScreen(
            installedVersion: '1.0',
            availableVersion: '2.0',
            state: state,
            onRetry: () => retry++,
            onUpdate: () => update++,
            onLater: (version) => later = version,
          ),
        ),
      );
      expect(find.text('Installed version: 1.0'), findsOneWidget);
      switch (state) {
        case UpdatePresentation.checking:
          expect(find.text('Checking for updates…'), findsOneWidget);
          expect(find.byType(ApprovedSkeleton), findsOneWidget);
        case UpdatePresentation.current:
          expect(find.text('MirrorLine is up to date.'), findsOneWidget);
        case UpdatePresentation.failed:
          expect(find.text('Couldn’t check for updates.'), findsOneWidget);
          await tap(tester, 'Retry');
          expect(retry, 1);
        case UpdatePresentation.available:
          expect(
            find.text('A new version of MirrorLine is available.'),
            findsOneWidget,
          );
          expect(find.text('2.0'), findsOneWidget);
          await tap(tester, 'Update');
          await tap(tester, 'Later');
          expect(update, 1);
          expect(later, '2.0');
      }
    }
  });

  for (final role in SettingsRole.values) {
    final id = role == SettingsRole.main ? 'MS08' : 'SS07';
    testWidgets('$id default diagnostics capability and copy', (tester) async {
      var copies = 0;
      await tester.pumpWidget(
        app(
          SafeDiagnosticsScreen(
            role: role,
            features: const {SourceCapability.calls: ApprovedStatus.active},
            onCopy: () => copies++,
          ),
        ),
      );
      expect(
        find.text(role == SettingsRole.main ? 'Main Phone' : 'Source Phone'),
        findsOneWidget,
      );
      expect(find.text('Call monitoring'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      await tap(tester, 'Copy report');
      expect(copies, 1);
    });
  }

  for (final role in SettingsRole.values) {
    final id = role == SettingsRole.main ? 'MS09' : 'SS09';
    testWidgets('$id default sign out consequence and confirmation', (
      tester,
    ) async {
      var confirmed = 0;
      var cancelled = 0;
      await tester.pumpWidget(
        app(
          SignOutConfirmationScreen(
            role: role,
            onConfirm: () => confirmed++,
            onCancel: () => cancelled++,
          ),
        ),
      );
      expect(
        find.text(
          role == SettingsRole.main
              ? 'You won’t see new activity on this Main Phone.'
              : 'The account session on this phone will be removed. Existing Android permissions remain unchanged and can be reviewed in Android settings. Forwarding status is not verified.',
        ),
        findsOneWidget,
      );
      await tap(tester, 'Cancel');
      expect(cancelled, 1);
      expect(confirmed, 0);
      await tap(tester, 'Sign out');
      expect(confirmed, 1);
    });
  }

  testWidgets('SS03 default reliability statuses and supported action', (
    tester,
  ) async {
    SourceCapability? opened;
    await tester.pumpWidget(
      app(
        ReliabilitySettingsScreen(
          battery: PermissionPresentation.recommended,
          autoStart: PermissionPresentation.unavailable,
          guidance: 'Device-specific guidance',
          onOpen: (value) => opened = value,
        ),
      ),
    );
    expect(find.text('Device-specific guidance'), findsOneWidget);
    expect(find.text('Battery optimization'), findsOneWidget);
    expect(find.text('Auto-start'), findsOneWidget);
    expect(find.text('Recommended action'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    await tap(tester, 'Open Settings');
    expect(opened, SourceCapability.battery);
  });

  testWidgets('SS08 warning continues to password reauthentication', (
    tester,
  ) async {
    var cancelled = 0;
    String? submitted;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => RemoveMainWarningScreen(
            onCancel: () => cancelled++,
            onContinue: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => UnpairReauthenticationScreen(
                  phase: PairingPhase.active,
                  onConfirm: (password) => submitted = password,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text(
        'After removing this connection, you can pair with a new Main Phone.',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Cancel');
    expect(cancelled, 1);
    expect(submitted, isNull);
    await tap(tester, 'Remove current connection');
    expect(find.byType(UnpairReauthenticationScreen), findsOneWidget);
    expect(submitted, isNull);
    await tester.enterText(find.byType(TextField), 'secret');
    await tap(tester, 'Remove current connection');
    expect(submitted, 'secret');
  });

  testWidgets('SS02 default permission overview and settings detail', (
    tester,
  ) async {
    SourceCapability? selected;
    var opened = 0;
    await tester.pumpWidget(
      app(
        SourcePermissionOverviewScreen(
          title: 'Android permissions',
          states: const {SourceCapability.apps: PermissionPresentation.denied},
          onCapability: (value) => selected = value,
          onContinue: () {},
        ),
      ),
    );
    expect(find.text('Android permissions'), findsOneWidget);
    expect(find.text('App notifications'), findsOneWidget);
    expect(find.text('Disabled'), findsOneWidget);
    final row = find.ancestor(
      of: find.text('App notifications'),
      matching: find.byType(ApprovedRow),
    );
    await tester.ensureVisible(row);
    await tester.tap(
      find.descendant(of: row, matching: find.text('View details')),
    );
    expect(selected, SourceCapability.apps);
    await tester.pumpWidget(
      app(
        SourceCapabilityPermissionScreen(
          capability: SourceCapability.apps,
          state: PermissionPresentation.denied,
          onRequest: () {},
          onSettings: () => opened++,
          onContinue: () {},
        ),
      ),
    );
    expect(
      find.text('Forwards notifications only from apps you select.'),
      findsOneWidget,
    );
    await tap(tester, 'Open Settings');
    expect(opened, 1);
  });

  testWidgets('X08 skeleton form event device and conversation geometry', (
    tester,
  ) async {
    for (final shape in SkeletonShape.values) {
      await tester.pumpWidget(
        app(Scaffold(body: ApprovedSkeleton(shape: shape))),
      );
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      final boxes = tester
          .widgetList<FractionallySizedBox>(
            find.descendant(
              of: find.byType(ApprovedSkeleton),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .toList();
      expect(boxes.length, 3);
      expect(
        boxes.every(
          (box) =>
              box.widthFactor ==
              (shape == SkeletonShape.conversation ? .75 : 1),
        ),
        isTrue,
      );
      final containers = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(ApprovedSkeleton),
              matching: find.byType(Container),
            ),
          )
          .toList();
      expect(containers.length, 3);
      expect(
        containers.every(
          (box) =>
              box.constraints!.maxHeight ==
              switch (shape) {
                SkeletonShape.form => 52,
                SkeletonShape.devices => 72,
                SkeletonShape.events || SkeletonShape.conversation => 88,
              },
        ),
        isTrue,
      );
      final alignments = tester
          .widgetList<Align>(
            find.descendant(
              of: find.byType(ApprovedSkeleton),
              matching: find.byType(Align),
            ),
          )
          .toList();
      expect(
        alignments[1].alignment,
        shape == SkeletonShape.conversation
            ? Alignment.centerRight
            : Alignment.centerLeft,
      );
    }
  });

  for (final item in [
    (
      PersistentNoticeState.cached,
      'Couldn’t reach current data. Showing previously loaded content.',
    ),
    (PersistentNoticeState.attention, 'Some features need setup'),
    (
      PersistentNoticeState.updateAvailable,
      'A new version of MirrorLine is available.',
    ),
  ]) {
    testWidgets('X02 ${item.$1.name} banner resolves', (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ApprovedPersistentBanner(
              state: item.$1,
              onResolve: () => actions++,
            ),
          ),
        ),
      );
      expect(find.text(item.$2), findsOneWidget);
      await tap(tester, 'View details');
      expect(actions, 1);
    });
  }

  for (final item in [
    (
      EmptyPresentation.events,
      'No activity yet',
      'Calls, SMS, and notifications from your Source Phones will appear here.',
      'Retry',
    ),
    (
      EmptyPresentation.selectedApps,
      'No selected apps',
      'Only notifications from apps you select are forwarded.',
      'Choose apps',
    ),
    (
      EmptyPresentation.search,
      'No search results',
      'You can try another search.',
      'Clear search',
    ),
  ]) {
    testWidgets('X04 ${item.$1.name} empty state action', (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ApprovedEmptyState(state: item.$1, onAction: () => actions++),
          ),
        ),
      );
      expect(find.text(item.$2), findsOneWidget);
      expect(find.text(item.$3), findsOneWidget);
      await tap(tester, item.$4);
      expect(actions, 1);
    });
  }

  for (final item in [
    (FullPageRecoveryState.authentication, 'Sign in to continue.', 'Sign in'),
    (
      FullPageRecoveryState.contentUnavailable,
      'This content is unavailable.',
      'Retry',
    ),
    (
      FullPageRecoveryState.unsupported,
      'This feature is not supported on this device.',
      'Back',
    ),
  ]) {
    testWidgets('X05 ${item.$1.name} full page recovery', (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        app(FullPageRecoveryScreen(state: item.$1, onRecover: () => actions++)),
      );
      expect(find.text(item.$2), findsOneWidget);
      await tap(tester, item.$3);
      expect(actions, 1);
    });
  }

  testWidgets('X06 normal destructive security-sensitive confirmation', (
    tester,
  ) async {
    for (final item in [
      ('Continue?', 'Continue without changes.', false),
      ('Clear history?', 'Local history will be deleted.', true),
      ('Revoke session?', 'The other phone will be signed out.', true),
    ]) {
      var confirms = 0;
      var cancels = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SecurityConfirmationDialog(
              title: item.$1,
              consequences: item.$2,
              confirmLabel: 'Confirm',
              destructive: item.$3,
              onConfirm: () => confirms++,
              onCancel: () => cancels++,
            ),
          ),
        ),
      );
      expect(find.text(item.$1), findsOneWidget);
      expect(find.text(item.$2), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .autofocus,
        isTrue,
      );
      await tap(tester, 'Cancel');
      expect(cancels, 1);
      expect(confirms, 0);
      await tap(tester, 'Confirm');
      expect(confirms, 1);
    }
  });

  testWidgets('X06 session revoke invokes real security confirmation', (
    tester,
  ) async {
    var revoked = 0;
    await tester.pumpWidget(
      app(
        SessionDetailScreen(
          session: SessionPresentation(
            label: 'Other phone',
            lastLogin: DateTime.utc(2026),
            status: SessionPresentationStatus.active,
          ),
          onRevoke: () => revoked++,
        ),
      ),
    );
    await tap(tester, 'Revoke session');
    expect(find.byType(SecurityConfirmationDialog), findsOneWidget);
    expect(
      find.text('The phone using this session will need to sign in again.'),
      findsOneWidget,
    );
    await tap(tester, 'Cancel');
    expect(revoked, 0);
    await tap(tester, 'Revoke session');
    await tap(tester, 'Revoke session');
    expect(revoked, 1);
  });

  testWidgets('X07 modal sheet default submitting failed reauthentication', (
    tester,
  ) async {
    String? password;
    late StateSetter updateSheet;
    var busy = false;
    var failed = false;
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (sheetContext) => StatefulBuilder(
                  builder: (context, setState) {
                    updateSheet = setState;
                    return SizedBox(
                      height: 500,
                      child: ReauthenticationScreen(
                        processing: busy,
                        failed: failed,
                        onSubmit: (value) => password = value,
                        onCancel: () => Navigator.pop(sheetContext),
                      ),
                    );
                  },
                ),
              ),
              child: const Text('Open reauthentication'),
            ),
          ),
        ),
      ),
    );
    await tap(tester, 'Open reauthentication');
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Confirm your password to continue.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), 'secret');
    updateSheet(() => failed = true);
    await tester.pump();
    expect(find.text('Couldn’t confirm your password.'), findsOneWidget);
    await tap(tester, 'Continue');
    expect(password, 'secret');
    updateSheet(() => busy = true);
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
