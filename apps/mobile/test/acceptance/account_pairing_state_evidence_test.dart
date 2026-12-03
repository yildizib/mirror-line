import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:qr_flutter/qr_flutter.dart';

Widget app(Widget child, {Locale? locale}) => MaterialApp(
  locale: locale,
  theme: buildMirrorLineTheme(Brightness.light),
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: child,
);

void main() {
  testWidgets('A07 default accepts an email', (tester) async {
    String? submitted;
    await tester.pumpWidget(
      app(
        ForgotPasswordScreen(
          state: AccountRequestState.idle,
          onSubmit: (value) => submitted = value,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'person@example.test');
    await tester.tap(find.byType(FilledButton));
    expect(submitted, 'person@example.test');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('R02 Source confirmation and R08 default registration', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        ConfirmRoleScreen(
          role: PhoneRole.source,
          onConfirm: () => calls++,
          onBack: () {},
        ),
      ),
    );
    expect(
      find.text('This phone will send selected activity to your Main Phone.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpWidget(
      app(
        RegisterDeviceScreen(
          state: AccountRequestState.idle,
          onRegister: () => calls++,
        ),
      ),
    );
    expect(
      find.text(
        'MirrorLine will create a server-issued device identity and protected local keys before activating this role.',
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byType(FilledButton));
    expect(calls, 2);
  });

  testWidgets(
    'A10 visible banner defers exact version and dismissed hides it',
    (tester) async {
      String? later;
      Widget banner(bool dismissed) => app(
        Scaffold(
          body: OptionalUpdateBanner(
            version: '2.3.4',
            dismissed: dismissed,
            onUpdate: () {},
            onLater: (value) => later = value,
          ),
        ),
      );
      await tester.pumpWidget(banner(false));
      expect(
        find.text('A new version of MirrorLine is available.'),
        findsOneWidget,
      );
      expect(find.text('2.3.4'), findsOneWidget);
      await tester.tap(find.text('Later'));
      expect(later, '2.3.4');
      await tester.pumpWidget(banner(true));
      expect(find.text('Later'), findsNothing);
      expect(find.text('2.3.4'), findsNothing);
    },
  );

  testWidgets('A11 current and failed update check', (tester) async {
    var retries = 0;
    Widget screen(UpdatePresentation state) => app(
      UpdateStatusScreen(
        installedVersion: '1.0',
        state: state,
        onRetry: () => retries++,
        onUpdate: () {},
        onLater: (_) {},
      ),
    );
    await tester.pumpWidget(screen(UpdatePresentation.current));
    expect(find.text('MirrorLine is up to date.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await tester.pumpWidget(screen(UpdatePresentation.failed));
    expect(find.text('Couldn’t check for updates.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('A12 session list loading populated empty failed', (
    tester,
  ) async {
    var retries = 0;
    int? selected;
    final session = SessionPresentation(
      label: 'Work phone',
      lastLogin: DateTime(2025),
      status: SessionPresentationStatus.active,
    );
    Widget screen(SecurityListState state) => app(
      ActiveSessionsScreen(
        state: state,
        sessions: state == SecurityListState.populated ? [session] : [],
        onSession: (i) => selected = i,
        onRetry: () => retries++,
      ),
    );
    await tester.pumpWidget(screen(SecurityListState.loading));
    expect(find.byType(ApprovedSkeleton), findsOneWidget);
    await tester.pumpWidget(screen(SecurityListState.populated));
    expect(find.text('Work phone'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    await tester.tap(find.text('View details'));
    expect(selected, 0);
    await tester.pumpWidget(screen(SecurityListState.empty));
    expect(find.text('No other active sessions.'), findsOneWidget);
    await tester.pumpWidget(screen(SecurityListState.failed));
    expect(find.text('Couldn’t load sessions.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('A13 failed revocation shows recovery notice', (tester) async {
    await tester.pumpWidget(
      app(
        SessionDetailScreen(
          session: SessionPresentation(
            label: 'Work phone',
            lastLogin: DateTime(2025),
            status: SessionPresentationStatus.active,
          ),
          failed: true,
          onRevoke: () {},
        ),
      ),
    );
    expect(find.text('Couldn’t revoke the session.'), findsOneWidget);
    expect(find.text('Work phone'), findsOneWidget);
    expect(find.text('Revoke session'), findsOneWidget);
  });

  testWidgets('A14 security activity loading populated empty failed', (
    tester,
  ) async {
    var retries = 0;
    final event = SecurityActivityPresentation(
      kind: SecurityActivityKind.signIn,
      occurredAt: DateTime(2025),
      deviceLabel: 'Work phone',
    );
    Widget screen(SecurityListState state) => app(
      SecurityActivityScreen(
        state: state,
        events: state == SecurityListState.populated ? [event] : [],
        onRetry: () => retries++,
      ),
    );
    await tester.pumpWidget(screen(SecurityListState.loading));
    expect(find.byType(ApprovedSkeleton), findsOneWidget);
    await tester.pumpWidget(screen(SecurityListState.populated));
    expect(find.text('Successful sign-in'), findsOneWidget);
    expect(find.textContaining('Work phone'), findsOneWidget);
    await tester.pumpWidget(screen(SecurityListState.empty));
    expect(find.text('No security activity yet.'), findsOneWidget);
    await tester.pumpWidget(screen(SecurityListState.failed));
    expect(find.text('Couldn’t load security activity.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('R03 R04 R06 R07 replacement steps', (tester) async {
    var actions = 0;
    Widget screen(
      MainReplacementStep step, {
      bool processing = false,
      bool failed = false,
      bool returning = false,
    }) => app(
      MainReplacementScreen(
        step: step,
        processing: processing,
        failed: failed,
        returningMain: returning,
        onContinue: () => actions++,
        onCancel: () => actions++,
      ),
    );
    await tester.pumpWidget(screen(MainReplacementStep.existingMain));
    expect(find.text('This account already has a Main Phone'), findsOneWidget);
    await tester.tap(find.text('Keep current Main'));
    expect(actions, 1);
    await tester.pumpWidget(screen(MainReplacementStep.consequences));
    expect(
      find.textContaining('all Source connections will be removed'),
      findsOneWidget,
    );
    await tester.tap(find.text('Replace Main Phone'));
    expect(actions, 2);
    await tester.pumpWidget(screen(MainReplacementStep.finalConfirmation));
    expect(
      find.textContaining('all Source connections will be removed'),
      findsOneWidget,
    );
    expect(find.text('Replace Main Phone'), findsOneWidget);
    await tester.pumpWidget(
      screen(MainReplacementStep.finalConfirmation, processing: true),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.ancestor(
              of: find.text('Back'),
              matching: find.byType(TextButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(
      screen(MainReplacementStep.finalConfirmation, failed: true),
    );
    expect(
      find.text('The action couldn’t be completed. Try again.'),
      findsOneWidget,
    );
    await tester.pumpWidget(screen(MainReplacementStep.ready));
    expect(find.text('Add your first Source Phone.'), findsOneWidget);
    await tester.pumpWidget(screen(MainReplacementStep.ready, returning: true));
    expect(find.text('You can manage your Source Phones.'), findsOneWidget);
    await tester.tap(find.text('Manage devices'));
    expect(actions, 3);
  });

  testWidgets('P01 capacity and unavailable control add action', (
    tester,
  ) async {
    var adds = 0;
    Widget screen(int count, PairingPhase phase) => app(
      SourceListScreen(
        current: count,
        maximum: 5,
        phase: phase,
        onAdd: () => adds++,
        onManage: () {},
      ),
    );
    await tester.pumpWidget(screen(3, PairingPhase.active));
    expect(find.text('3 / 5 Source Phones'), findsOneWidget);
    await tester.tap(find.text('Add Source Phone'));
    expect(adds, 1);
    await tester.pumpWidget(screen(5, PairingPhase.active));
    expect(find.text('5 / 5 Source Phones'), findsOneWidget);
    expect(
      find.text('Remove an existing Source before adding a new one.'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pumpWidget(screen(1, PairingPhase.unavailable));
    expect(find.text('Pairing can’t be started right now.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('P02 checking and failed eligibility', (tester) async {
    var retries = 0;
    Widget screen(PairingPhase phase) =>
        app(PairingEligibilityScreen(phase: phase, onRetry: () => retries++));
    await tester.pumpWidget(screen(PairingPhase.checking));
    expect(
      find.bySemanticsLabel('Checking pairing availability…'),
      findsNWidgets(3),
    );
    expect(find.text('Try again'), findsNothing);
    await tester.pumpWidget(screen(PairingPhase.failed));
    expect(find.text('Pairing can’t be started right now.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });

  testWidgets('P03 limit and P04 introduction actions', (tester) async {
    var calls = 0;
    await tester.pumpWidget(app(PairingLimitScreen(onManage: () => calls++)));
    expect(find.text('You’ve reached the device limit'), findsOneWidget);
    await tester.tap(find.text('Manage devices'));
    await tester.pumpWidget(
      app(PairingIntroductionScreen(onContinue: () => calls++)),
    );
    expect(find.text('Get your Source Phone ready'), findsOneWidget);
    expect(find.textContaining('choose Source Phone'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    expect(calls, 2);
  });

  testWidgets('P05 expiring code and P06 unavailable scanner', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      app(
        MainPairingCodeScreen(
          payload: 'opaque',
          code: 'ABCDE23456',
          remaining: '00:10',
          phase: PairingPhase.expiring,
          onRefresh: () => calls++,
          onCancel: () {},
        ),
      ),
    );
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('ABCDE 23456'), findsOneWidget);
    expect(find.text('Code expires in 00:10'), findsOneWidget);
    expect(
      tester.widget<PairingMessage>(find.byType(PairingMessage)).warning,
      isTrue,
    );
    await tester.pumpWidget(
      app(
        SourceScannerScreen(
          phase: PairingPhase.unavailable,
          onScan: () {},
          onManual: () => calls++,
          onBack: () {},
        ),
      ),
    );
    expect(
      find.text('The scanner is unavailable on this device.'),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Enter code manually'));
    expect(calls, 1);
  });

  testWidgets('P07 invalid expired and submitting manual code', (tester) async {
    Widget screen(PairingPhase phase) =>
        app(ManualCodeScreen(phase: phase, onSubmit: (_) {}, onBack: () {}));
    for (final entry in {
      PairingPhase.invalid: 'This code is invalid. Check it and try again.',
      PairingPhase.expired:
          'This code has expired. Ask the Main Phone to generate a new code.',
      PairingPhase.codeUsed:
          'This code has already been used. Ask the Main Phone to generate a new code.',
    }.entries) {
      await tester.pumpWidget(screen(entry.key));
      expect(find.text(entry.value), findsOneWidget);
    }
    await tester.pumpWidget(screen(PairingPhase.submitting));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('P08 offers truthful scan recovery ${locale.languageCode}', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      var scans = 0;
      var cancellations = 0;
      Widget screen(PairingPhase phase) => app(
        InvalidPairingCodeScreen(
          phase: phase,
          onNewCode: () => scans++,
          onCancel: () => cancellations++,
        ),
        locale: locale,
      );
      for (final entry in <PairingPhase, String>{
        PairingPhase.invalid: tr ? 'Kod geçersiz.' : 'This code is invalid.',
        PairingPhase.expired: tr
            ? 'Kodun süresi doldu.'
            : 'This code has expired.',
        PairingPhase.codeUsed: tr
            ? 'Bu kod zaten kullanıldı.'
            : 'This code has already been used.',
      }.entries) {
        await tester.pumpWidget(screen(entry.key));
        expect(find.text(entry.value), findsOneWidget);
        expect(
          find.text(
            tr
                ? 'Ana Telefonda yeni bir kod oluşturulmasını iste.'
                : 'Ask the Main Phone to generate a new code.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(tr ? 'Yeniden tara' : 'Scan again'));
        await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      }
      expect(scans, 3);
      expect(cancellations, 3);
    });
  }

  testWidgets('P10 review default and submitting', (tester) async {
    var calls = 0;
    Widget screen(bool submitting) => app(
      ReviewSourceScreen(
        sourceName: 'Work phone',
        deviceLabel: 'Phone',
        submitting: submitting,
        onConfirm: () => calls++,
      ),
    );
    await tester.pumpWidget(screen(false));
    expect(find.text('Work phone'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    expect(calls, 1);
    await tester.pumpWidget(screen(true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('P11 success actions differ by role', (tester) async {
    var calls = 0;
    Widget screen(PairingRole role) => app(
      PairingSuccessScreen(
        role: role,
        sourceName: 'Work phone',
        onNext: () => calls++,
      ),
    );
    await tester.pumpWidget(screen(PairingRole.main));
    expect(find.text('Work phone — Source Phone added'), findsOneWidget);
    await tester.tap(find.text('View devices'));
    await tester.pumpWidget(screen(PairingRole.source));
    await tester.tap(find.text('Continue'));
    expect(calls, 2);
  });

  testWidgets('P12 failure reasons and quota action', (tester) async {
    var retry = 0;
    var manage = 0;
    for (final entry in {
      PairingPhase.genericFailure: 'Pairing couldn’t be completed.',
      PairingPhase.rejected: 'Pairing was rejected.',
      PairingPhase.timedOut: 'Pairing timed out.',
      PairingPhase.quotaChanged:
          'Remove an existing Source before adding a new one.',
    }.entries) {
      await tester.pumpWidget(
        app(
          PairingFailureScreen(
            phase: entry.key,
            onRetry: () => retry++,
            onCancel: () {},
            onManage: () => manage++,
          ),
        ),
      );
      expect(find.text(entry.value), findsWidgets);
      await tester.tap(
        find.text(
          entry.key == PairingPhase.quotaChanged
              ? 'Manage devices'
              : 'Try again',
        ),
      );
    }
    expect(retry, 3);
    expect(manage, 1);
  });

  testWidgets('P13 connected and unavailable P14 removal warning', (
    tester,
  ) async {
    var calls = 0;
    Widget screen(PairingPhase phase, {String? mainName}) => app(
      AlreadyPairedScreen(
        phase: phase,
        mainName: mainName,
        onRemove: () => calls++,
      ),
    );
    await tester.pumpWidget(
      screen(PairingPhase.connected, mainName: 'My Main Phone'),
    );
    expect(find.text('My Main Phone'), findsOneWidget);
    expect(
      find.text(
        'Remove the current connection before pairing with a new Main.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove current connection'));
    await tester.pumpWidget(screen(PairingPhase.mainUnavailable));
    expect(find.text('Main Phone'), findsOneWidget);
    expect(
      find.text(
        'The current Main Phone is unavailable. A new pairing cannot start.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(
      app(RemoveMainWarningScreen(onContinue: () => calls++, onCancel: () {})),
    );
    expect(
      find.text(
        'After removing this connection, you can pair with a new Main Phone.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(FilledButton));
    expect(calls, 2);
  });

  testWidgets('P15 failed authentication P16 removed P17 verified', (
    tester,
  ) async {
    String? password;
    var calls = 0;
    await tester.pumpWidget(
      app(
        UnpairReauthenticationScreen(
          phase: PairingPhase.failed,
          onConfirm: (value) => password = value,
        ),
      ),
    );
    expect(find.text('Pairing couldn’t be completed.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.byType(FilledButton));
    expect(password, 'secret');
    await tester.pumpWidget(
      app(ConnectionRemovedScreen(onStartNew: () => calls++)),
    );
    expect(
      find.text('This Source is ready for a new pairing.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Start new pairing'));
    await tester.pumpWidget(
      app(
        PairingSecurityStatusScreen(
          phase: PairingPhase.verified,
          onContinue: () => calls++,
          onCancel: () {},
        ),
      ),
    );
    expect(find.text('The comparison was verified.'), findsOneWidget);
    expect(
      tester.widget<PairingMessage>(find.byType(PairingMessage)).success,
      isTrue,
    );
    await tester.tap(find.text('Confirm'));
    expect(calls, 2);
  });
}
