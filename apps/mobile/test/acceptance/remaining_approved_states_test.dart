import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:mirrorline/shared/widgets/approved_feedback.dart';

void main() {
  Widget app(Widget child, {String locale = 'en'}) => MaterialApp(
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
    home: child,
  );

  testWidgets('A01 startup states and A06 invalid show distinct feedback', (
    tester,
  ) async {
    await tester.pumpWidget(app(const AccountLaunchScreen()));
    expect(find.text('Preparing MirrorLine…'), findsOneWidget);
    expect(find.text('Startup is taking longer than expected.'), findsNothing);
    await tester.pumpWidget(app(const AccountLaunchScreen(slow: true)));
    expect(
      find.text('Startup is taking longer than expected.'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      app(
        ChangeRegistrationEmailScreen(
          state: ChangeEmailPresentation.invalid,
          onSubmit: (_) {},
          onBack: () {},
        ),
      ),
    );
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });

  testWidgets(
    'A03/A04 retain required submitting offline and validation states',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        app(
          SignInScreen(
            viewModel: const SignInViewModel(
              state: AccountRequestState.submitting,
            ),
            onSubmit: (_, _) {},
            onForgotPassword: () {},
            onCreateAccount: () {},
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.pumpWidget(
        app(
          SignInScreen(
            viewModel: const SignInViewModel(
              state: AccountRequestState.offline,
            ),
            onSubmit: (_, _) {},
            onForgotPassword: () {},
            onCreateAccount: () {},
          ),
          locale: 'tr',
        ),
      );
      expect(find.byType(InlineMessage), findsOneWidget);
      await tester.pumpWidget(
        app(
          CreateAccountScreen(
            viewModel: const CreateAccountViewModel(
              emailError: 'Email is invalid.',
              passwordError: 'Password is too short.',
              confirmPasswordError: 'Passwords do not match.',
              termsError: 'Accept the terms.',
            ),
            onSubmit: (_, _, _, _) {},
            onSignIn: () {},
          ),
        ),
      );
      expect(find.text('Email is invalid.'), findsOneWidget);
      expect(find.text('Accept the terms.'), findsOneWidget);
      await tester.pumpWidget(
        app(
          CreateAccountScreen(
            viewModel: const CreateAccountViewModel(
              state: AccountRequestState.offline,
            ),
            onSubmit: (_, _, _, _) {},
            onSignIn: () {},
          ),
          locale: 'tr',
        ),
      );
      expect(
        find.text('Çevrim dışısın. Bağlantını kontrol edip tekrar dene.'),
        findsOneWidget,
      );
      await tester.pumpWidget(
        app(
          CreateAccountScreen(
            viewModel: const CreateAccountViewModel(
              state: AccountRequestState.submitting,
            ),
            onSubmit: (_, _, _, _) {},
            onSignIn: () {},
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('A05 pending A07 and A09 retain their public state affordances', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        VerifyEmailScreen(
          email: 'person@example.test',
          state: VerificationState.pending,
          onCheckAgain: () {},
          onResend: () {},
          onChangeEmail: () {},
          onSignOut: () {},
        ),
      ),
    );
    expect(find.textContaining('person@example.test'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    for (final state in [
      AccountRequestState.idle,
      AccountRequestState.submitting,
      AccountRequestState.success,
    ]) {
      var submissions = 0;
      await tester.pumpWidget(
        app(
          ForgotPasswordScreen(
            state: state,
            email: 'reset@example.test',
            errorText: state == AccountRequestState.idle
                ? 'Enter a valid email.'
                : null,
            onSubmit: (_) => submissions++,
          ),
          locale: 'tr',
        ),
      );
      final submit = tester.widget<FilledButton>(find.byType(FilledButton));
      if (state == AccountRequestState.submitting) {
        expect(submit.onPressed, isNull);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      } else if (state == AccountRequestState.success) {
        expect(submit.onPressed, isNull);
        expect(submissions, 0);
      } else {
        expect(submit.onPressed, isNotNull);
        await tester.ensureVisible(find.byType(FilledButton));
        await tester.tap(find.byType(FilledButton));
        expect(submissions, 1);
      }
      if (state == AccountRequestState.idle) {
        expect(find.text('Enter a valid email.'), findsOneWidget);
      }
      if (state == AccountRequestState.success) {
        expect(
          find.text(
            'İsteğin kabul edildi. Eşleşen bir hesap varsa yönergeler gönderilebilir. Teslimat doğrulanmadı.',
          ),
          findsOneWidget,
        );
      }
    }
    await tester.pumpWidget(
      app(
        NewPasswordScreen(state: AccountRequestState.idle, onSubmit: (_, _) {}),
      ),
    );
    expect(find.byType(InlineMessage), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(
      app(
        NewPasswordScreen(
          state: AccountRequestState.idle,
          passwordError: 'Use a longer password.',
          confirmationError: 'Passwords do not match.',
          onSubmit: (_, _) {},
        ),
      ),
    );
    expect(find.text('Use a longer password.'), findsOneWidget);
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });

  testWidgets('X01 X03 X08 and X09 render every required public variant', (
    tester,
  ) async {
    var actions = 0;
    await tester.pumpWidget(app(const Scaffold(body: SizedBox())));

    for (final state in SnackbarPresentation.values) {
      final context = tester.element(find.byType(Scaffold));
      ScaffoldMessenger.of(context).showSnackBar(
        approvedSnackbar(
          context,
          state: state,
          message: 'Snackbar ${state.name}',
          action: 'Resolve ${state.name}',
          onAction: () => actions++,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Snackbar ${state.name}'), findsOneWidget);
      expect(
        tester.widget<InlineMessage>(find.byType(InlineMessage)).tone,
        switch (state) {
          SnackbarPresentation.success => MessageTone.success,
          SnackbarPresentation.neutral => MessageTone.neutral,
          SnackbarPresentation.warning => MessageTone.warning,
        },
      );
      final action = tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      expect(action.onPressed, isNotNull);
      action.onPressed();
      expect(actions, SnackbarPresentation.values.indexOf(state) + 1);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await tester.pumpAndSettle();
    }

    for (final notice in [
      (message: 'Try again.', action: 'Retry', available: true),
      (message: 'Open Settings.', action: 'Settings', available: true),
      (message: 'Unavailable.', action: null, available: false),
    ]) {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: RecoveryNotice(
              message: notice.message,
              action: notice.action,
              warning: notice.available,
              onAction: notice.available ? () => actions++ : null,
            ),
          ),
        ),
      );
      expect(find.text(notice.message), findsOneWidget);
      final action = find.byType(TextButton);
      if (notice.available) {
        expect(action, findsOneWidget);
        expect(tester.widget<TextButton>(action).onPressed, isNotNull);
        await tester.tap(action);
      } else {
        expect(action, findsNothing);
      }
    }
    expect(actions, SnackbarPresentation.values.length + 2);

    for (final shape in SkeletonShape.values) {
      await tester.pumpWidget(app(ApprovedSkeleton(shape: shape)));
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      expect(find.byType(Container), findsNWidgets(3));
    }

    for (final state in SyncNoticeState.values) {
      final before = actions;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SyncStatusNotice(state: state, onResolve: () => actions++),
          ),
        ),
      );
      final expected = switch (state) {
        SyncNoticeState.synchronizing => 'Synchronizing…',
        SyncNoticeState.delayed =>
          'Sync is delayed. Showing previously loaded content.',
        SyncNoticeState.mailboxExpired =>
          'Activity not received within seven days has expired.',
        SyncNoticeState.securityCheck =>
          'A security check is needed before sync can continue.',
      };
      expect(find.text(expected), findsOneWidget);
      final resolve = find.text('View details');
      if (state == SyncNoticeState.synchronizing) {
        expect(resolve, findsNothing);
        expect(actions, before);
      } else {
        expect(resolve, findsOneWidget);
        await tester.tap(resolve);
        expect(actions, before + 1);
      }
    }
  });
}
