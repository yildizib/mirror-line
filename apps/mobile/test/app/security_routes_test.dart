import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void main() {
  late _Gateway gateway;
  late _Store store;

  Future<void> show(WidgetTester tester) async {
    gateway = _Gateway();
    store = _Store();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(
            AccountSessionFacade(gateway: gateway, tokenStore: store),
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const SecurityHubScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'session details confirm revoke and display terminal server state',
    (tester) async {
      await show(tester);
      await tester.tap(find.text('Active sessions'));
      await tester.pumpAndSettle();
      expect(gateway.listCalls, 1);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.textContaining('device-other'), findsNothing);
      expect(find.textContaining('session-one'), findsNothing);
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(gateway.detailIds, ['session-one']);
      expect(find.text('Session detail'), findsOneWidget);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.textContaining('device-other'), findsNothing);
      expect(find.textContaining('session-one'), findsNothing);
      await tester.tap(find.text('Revoke session'));
      await tester.pumpAndSettle();
      expect(gateway.revokedIds, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Revoke session'),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.revokedIds, ['session-one']);
      expect(gateway.detailIds, ['session-one', 'session-one']);
      expect(find.text('Revoked'), findsOneWidget);
      expect(find.text('Revoke session'), findsNothing);
      expect(store.tokens, isNotNull);
    },
  );

  testWidgets('audit route loads safe labels and never renders raw metadata', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Security activity'));
    await tester.pumpAndSettle();
    expect(gateway.auditCalls, 1);
    expect(find.text('Successful sign-in'), findsOneWidget);
    expect(find.text('Security check'), findsOneWidget);
    expect(find.textContaining('private-correlation'), findsNothing);
    expect(find.textContaining('unknown-raw-event'), findsNothing);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Security'), findsOneWidget);
  });

  testWidgets('neutral missing session keeps login; expired caller exits', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Active sessions'));
    await tester.pumpAndSettle();
    gateway.detailError = const AccountApiException(
      'AUTH_SESSION_EXPIRED',
      statusCode: 404,
    );
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(store.tokens, isNotNull);
    expect(find.byType(PrimaryAppShell), findsNothing);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    gateway.detailError = const AccountApiException(
      'AUTH_SESSION_EXPIRED',
      statusCode: 401,
    );
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(store.tokens, isNull);
    expect(find.byType(PrimaryAppShell), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Create account'),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PrimaryAppShell), findsOneWidget);
  });
}

class _Store implements AccountTokenStore {
  AccountTokenSet? tokens = const AccountTokenSet(
    accessToken: 'bearer',
    refreshToken: 'refresh',
    userId: 'user',
    deviceId: 'device',
  );
  @override
  Future<AccountTokenSet?> read() async => tokens;
  @override
  Future<void> write(AccountTokenSet value) async => tokens = value;
  @override
  Future<void> clear() async => tokens = null;
}

class _Gateway implements AccountApiGateway {
  int listCalls = 0;
  int auditCalls = 0;
  final detailIds = <String>[];
  final revokedIds = <String>[];
  AccountApiException? detailError;

  Map<String, Object?> get session => {
    'sessionId': 'session-one',
    'deviceId': 'device-other',
    'issuedAt': '2026-01-01T00:00:00Z',
    'expiresAt': '2027-01-01T00:00:00Z',
    'status': revokedIds.isEmpty ? 'ACTIVE' : 'REVOKED',
    'endedAt': revokedIds.isEmpty ? null : '2026-11-29T00:00:00Z',
  };

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async => [];

  @override
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) async {
    expect(accessToken, 'bearer');
    listCalls++;
    return [session];
  }

  @override
  Future<Map<String, Object?>> sessionDetail(
    String accessToken,
    String sessionId,
  ) async {
    expect(accessToken, 'bearer');
    detailIds.add(sessionId);
    if (detailError != null) throw detailError!;
    return session;
  }

  @override
  Future<void> revokeSession(String accessToken, String sessionId) async {
    expect(accessToken, 'bearer');
    revokedIds.add(sessionId);
  }

  @override
  Future<List<Map<String, Object?>>> securityAudit(
    String accessToken, {
    int limit = 50,
    int? before,
  }) async {
    expect(accessToken, 'bearer');
    auditCalls++;
    return [
      {
        'id': 2,
        'eventType': 'SESSION_CREATED',
        'result': 'SUCCESS',
        'occurredAt': '2026-11-29T00:00:00Z',
        'correlationId': 'private-correlation',
      },
      {
        'id': 1,
        'eventType': 'unknown-raw-event',
        'result': 'DENIED',
        'occurredAt': '2026-11-28T00:00:00Z',
      },
    ];
  }

  @override
  Future<void> logout(String accessToken) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
