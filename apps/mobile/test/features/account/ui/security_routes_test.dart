import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

const _issued = '2025-01-02T12:00:00Z';
const _login = '2025-06-03T14:00:00Z';

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = const AccountTokenSet(
    accessToken: 'access',
    refreshToken: 'refresh',
    userId: 'user',
    deviceId: 'same-device',
  );

  @override
  Future<void> clear() async => value = null;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
}

class _Gateway implements AccountApiGateway {
  bool loginFails = false;
  int lastLoginCalls = 0;
  String? revoked;
  int logouts = 0;
  List<Map<String, Object?>> audit = [];
  bool pagedSessions = false;
  int failSessions = 0;
  int failAudit = 0;
  final sessionCursors = <String?>[];
  final auditCursors = <int?>[];

  Map<String, Object?> session(String id, {required bool current}) => {
    'sessionId': id,
    'deviceId': 'same-device',
    'issuedAt': _issued,
    'expiresAt': '2030-01-01T00:00:00Z',
    'status': revoked == id ? 'REVOKED' : 'ACTIVE',
    'current': current,
  };

  @override
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) async {
    sessionCursors.add(before);
    if (failSessions > 0) {
      failSessions--;
      throw const AccountApiException('NETWORK_ERROR');
    }
    if (pagedSessions) {
      return before == null
          ? List.generate(
              limit,
              (index) => session('session-$index', current: index == 0),
            )
          : [session('older-session', current: false)];
    }
    return [
      session('current-id', current: true),
      session('other-id', current: false),
    ];
  }

  @override
  Future<Map<String, Object?>> sessionDetail(String token, String id) async =>
      session(id, current: id == 'current-id');

  @override
  Future<Map<String, Object?>> lastLogin(String token) async {
    lastLoginCalls++;
    if (loginFails) throw const AccountApiException('NETWORK_ERROR');
    return {'occurredAt': _login, 'deviceId': 'same-device'};
  }

  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    {
      'deviceId': 'same-device',
      'displayName': 'My phone',
      'role': 'MAIN',
      'status': 'ACTIVE',
      'createdAt': _issued,
    },
  ];

  @override
  Future<void> revokeSession(String token, String id) async => revoked = id;

  @override
  Future<void> logout(String token) async => logouts++;

  @override
  Future<List<Map<String, Object?>>> securityAudit(
    String token, {
    int limit = 50,
    int? before,
  }) async {
    auditCursors.add(before);
    if (failAudit > 0) {
      failAudit--;
      throw const AccountApiException('NETWORK_ERROR');
    }
    return audit
        .where((event) => before == null || (event['id']! as int) < before)
        .take(limit)
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(
  Widget child,
  _Gateway gateway,
  _Tokens tokens, {
  Locale locale = const Locale('en'),
}) => ProviderScope(
  overrides: [
    accountSessionFacadeProvider.overrideWithValue(
      AccountSessionFacade(gateway: gateway, tokenStore: tokens),
    ),
  ],
  child: MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: buildMirrorLineTheme(Brightness.light),
    home: child,
  ),
);

void main() {
  testWidgets('history loads last login and marks only current session', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(
      _app(const SessionHistoryRoute(), gateway, _Tokens()),
    );
    await tester.pumpAndSettle();

    expect(gateway.lastLoginCalls, 1);
    final context = tester.element(find.byType(ActiveSessionsScreen));
    expect(
      find.text(localActivityTime(context, DateTime.parse(_login))),
      findsOneWidget,
    );
    expect(find.text('My phone'), findsNWidgets(2));
    expect(find.text('This session'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('current-id'), findsNothing);
    expect(find.text('same-device'), findsNothing);
  });

  testWidgets('last login failure is visible without hiding sessions', (
    tester,
  ) async {
    final gateway = _Gateway()..loginFails = true;
    await tester.pumpWidget(
      _app(const SessionHistoryRoute(), gateway, _Tokens()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Last login unavailable.'), findsOneWidget);
    expect(find.text('This session'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('session history can load an older page', (tester) async {
    final gateway = _Gateway()..pagedSessions = true;
    await tester.pumpWidget(
      _app(const SessionHistoryRoute(), gateway, _Tokens()),
    );
    await tester.pumpAndSettle();
    final more = find.text('Load more');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(gateway.sessionCursors, [null, 'session-49']);
    expect(find.text('My phone'), findsNWidgets(51));
    expect(more, findsNothing);
  });

  testWidgets('security activity can load an older audit page', (tester) async {
    final gateway = _Gateway()
      ..audit = [
        for (var id = 51; id > 0; id--)
          {
            'id': id,
            'eventType': id == 1 ? 'PAIRING_COMPLETION' : 'SESSION_CREATED',
            'result': 'SUCCESS',
            'occurredAt': _issued,
          },
      ];
    await tester.pumpWidget(
      _app(const SecurityActivityRoute(), gateway, _Tokens()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pairing completed'), findsNothing);
    final more = find.text('Load more');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(gateway.auditCursors, [null, 2]);
    expect(find.text('Pairing completed'), findsOneWidget);
    expect(more, findsNothing);
  });

  for (final tr in [false, true]) {
    final locale = Locale(tr ? 'tr' : 'en');
    final current = tr ? 'Bu oturum' : 'This session';
    final more = tr ? 'Daha fazla göster' : 'Load more';
    final retry = tr ? 'Yeniden dene' : 'Retry';
    final sessionFailure = tr
        ? 'Oturumlar yüklenemedi.'
        : 'Couldn’t load sessions.';
    final sessionAppendFailure = tr
        ? 'Daha fazla oturum yüklenemedi.'
        : 'Couldn’t load more sessions.';
    final auditFailure = tr
        ? 'Güvenlik etkinliği yüklenemedi.'
        : 'Couldn’t load security activity.';
    final auditAppendFailure = tr
        ? 'Daha fazla güvenlik etkinliği yüklenemedi.'
        : 'Couldn’t load more security activity.';
    final signIn = tr ? 'Başarılı giriş' : 'Successful sign-in';
    final pairing = tr ? 'Eşleştirme tamamlandı' : 'Pairing completed';

    testWidgets(
      '${locale.languageCode}: session first-page failure hides cached rows and retries first page',
      (tester) async {
        final gateway = _Gateway()..pagedSessions = true;
        final tokens = _Tokens();
        await tester.pumpWidget(
          _app(
            const SessionHistoryRoute(key: ValueKey(1)),
            gateway,
            tokens,
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(current), findsOneWidget);
        gateway.failSessions = 1;
        await tester.pumpWidget(
          _app(
            const SessionHistoryRoute(key: ValueKey(2)),
            gateway,
            tokens,
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(sessionFailure), findsOneWidget);
        expect(find.text(current), findsNothing);
        expect(find.text(more), findsNothing);
        final retryAgain = tester
            .widget<ActiveSessionsScreen>(find.byType(ActiveSessionsScreen))
            .onRetry;
        await tester.tap(find.text(retry));
        retryAgain();
        await tester.pumpAndSettle();
        expect(gateway.sessionCursors, [null, null, null]);
        expect(find.text(current), findsOneWidget);
        expect(find.text(more), findsOneWidget);
      },
    );

    testWidgets(
      '${locale.languageCode}: session append failure retains rows and retries same cursor',
      (tester) async {
        final gateway = _Gateway()..pagedSessions = true;
        await tester.pumpWidget(
          _app(const SessionHistoryRoute(), gateway, _Tokens(), locale: locale),
        );
        await tester.pumpAndSettle();
        gateway.failSessions = 1;
        await tester.ensureVisible(find.text(more));
        await tester.tap(find.text(more));
        await tester.pumpAndSettle();
        expect(find.text(current), findsOneWidget);
        expect(find.text(sessionAppendFailure), findsOneWidget);
        expect(find.text(more), findsNothing);
        await tester.ensureVisible(find.text(retry));
        await tester.tap(find.text(retry));
        await tester.pumpAndSettle();
        expect(gateway.sessionCursors, [null, 'session-49', 'session-49']);
        expect(find.text('My phone'), findsNWidgets(51));
        expect(find.text(sessionAppendFailure), findsNothing);
        expect(find.text(more), findsNothing);
      },
    );

    testWidgets(
      '${locale.languageCode}: audit first-page failure hides cached rows and retries first page',
      (tester) async {
        final gateway = _Gateway()..audit = _auditPages();
        final tokens = _Tokens();
        await tester.pumpWidget(
          _app(
            const SecurityActivityRoute(key: ValueKey(1)),
            gateway,
            tokens,
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(signIn), findsWidgets);
        gateway.failAudit = 1;
        await tester.pumpWidget(
          _app(
            const SecurityActivityRoute(key: ValueKey(2)),
            gateway,
            tokens,
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(auditFailure), findsOneWidget);
        expect(find.text(signIn), findsNothing);
        expect(find.text(more), findsNothing);
        final retryAgain = tester
            .widget<SecurityActivityScreen>(find.byType(SecurityActivityScreen))
            .onRetry;
        await tester.tap(find.text(retry));
        retryAgain();
        await tester.pumpAndSettle();
        expect(gateway.auditCursors, [null, null, null]);
        expect(find.text(signIn), findsWidgets);
        expect(find.text(more), findsOneWidget);
      },
    );

    testWidgets(
      '${locale.languageCode}: audit append failure retains rows and retries same cursor',
      (tester) async {
        final gateway = _Gateway()..audit = _auditPages();
        await tester.pumpWidget(
          _app(
            const SecurityActivityRoute(),
            gateway,
            _Tokens(),
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        gateway.failAudit = 1;
        await tester.ensureVisible(find.text(more));
        await tester.tap(find.text(more));
        await tester.pumpAndSettle();
        expect(find.text(signIn), findsWidgets);
        expect(find.text(auditAppendFailure), findsOneWidget);
        expect(find.text(more), findsNothing);
        await tester.ensureVisible(find.text(retry));
        await tester.tap(find.text(retry));
        await tester.pumpAndSettle();
        expect(gateway.auditCursors, [null, 2, 2]);
        expect(find.text(pairing), findsOneWidget);
        expect(find.text(auditAppendFailure), findsNothing);
        expect(find.text(more), findsNothing);
      },
    );
  }

  testWidgets('revoking another session on this device does not sign out', (
    tester,
  ) async {
    final gateway = _Gateway();
    final tokens = _Tokens();
    await tester.pumpWidget(_app(const SessionHistoryRoute(), gateway, tokens));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View details').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke session'));
    await tester.pumpAndSettle();
    expect(
      find.text('The phone using this session will need to sign in again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Revoke session').last);
    await tester.pumpAndSettle();
    expect(gateway.revoked, 'other-id');
    expect(gateway.logouts, 0);
    expect(tokens.value, isNotNull);
    expect(find.text('Revoked'), findsOneWidget);
  });

  testWidgets('revoking current session clears login and leaves detail', (
    tester,
  ) async {
    final gateway = _Gateway();
    final tokens = _Tokens();
    await tester.pumpWidget(_app(const SessionHistoryRoute(), gateway, tokens));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View details').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke session'));
    await tester.pumpAndSettle();
    expect(find.text('You will be signed out on this phone.'), findsOneWidget);
    await tester.tap(find.text('Revoke session').last);
    await tester.pumpAndSettle();
    expect(gateway.revoked, 'current-id');
    expect(gateway.logouts, 1);
    expect(tokens.value, isNull);
    expect(find.byType(SessionDetailRoute), findsNothing);
  });

  testWidgets('audit maps server codes without exposing raw fields', (
    tester,
  ) async {
    final gateway = _Gateway()
      ..audit = [
        for (final (index, code, result) in [
          (1, 'SESSION_CREATED', 'SUCCESS'),
          (2, 'PAIRING_CONFIRMATION', 'FAILURE'),
          (3, 'KEY_ROTATION_ACTIVATED', 'SUCCESS'),
          (4, 'PRIVATE_RAW_CODE', 'SUCCESS'),
        ])
          {
            'id': index,
            'eventType': code,
            'result': result,
            'occurredAt': _issued,
            'deviceId': 'secret-device',
            'correlationId': index == 2
                ? '11111111-1111-4111-8111-111111111111'
                : 'secret-correlation',
            'reasonCode': index == 2
                ? 'PAIRING_PROOF_INVALID'
                : 'secret-reason',
            'ipAddress': '192.0.2.1',
          },
      ];
    await tester.pumpWidget(
      _app(const SecurityActivityRoute(), gateway, _Tokens()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Successful sign-in'), findsOneWidget);
    expect(find.text('Pairing rejected'), findsOneWidget);
    expect(find.text('Security keys updated'), findsOneWidget);
    expect(find.text('Security check'), findsOneWidget);
    expect(find.textContaining('Invalid pairing proof'), findsOneWidget);
    expect(
      find.textContaining('11111111-1111-4111-8111-111111111111'),
      findsOneWidget,
    );
    for (final secret in [
      'PRIVATE_RAW_CODE',
      'secret-device',
      'secret-correlation',
      'secret-reason',
      '192.0.2.1',
    ]) {
      expect(find.textContaining(secret), findsNothing);
    }
  });
}

List<Map<String, Object?>> _auditPages() => [
  for (var id = 51; id > 0; id--)
    {
      'id': id,
      'eventType': id == 1 ? 'PAIRING_COMPLETION' : 'SESSION_CREATED',
      'result': 'SUCCESS',
      'occurredAt': _issued,
    },
];
