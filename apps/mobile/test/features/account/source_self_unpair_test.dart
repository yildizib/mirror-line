import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui_service/source_self_unpair_controller.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';

const _tokens = AccountTokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  userId: 'u',
  deviceId: 'source',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = _tokens;
  bool failClear = false;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async {
    if (failClear) throw StateError('storage');
    value = null;
  }
}

class _Association implements AccountDeviceAssociationStore {
  AccountDeviceAssociation? value = const AccountDeviceAssociation(
    'a@example.com',
    'u',
    'source',
  );
  @override
  Future<AccountDeviceAssociation?> read() async => value;
  @override
  Future<void> write(AccountDeviceAssociation association) async =>
      value = association;
  Completer<void>? clearGate;
  final clearStarted = Completer<void>();
  @override
  Future<void> clear() async {
    if (clearGate != null) {
      if (!clearStarted.isCompleted) clearStarted.complete();
      await clearGate!.future;
    }
    value = null;
  }
}

class _Transport implements AccountHttpTransport {
  final requests = <AccountHttpRequest>[];
  int response = 204;
  String role = 'SOURCE';
  bool revokedLogin = false;
  Completer<void>? gate;
  final started = Completer<void>();
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    if (request.path == '/v1/auth/refresh') {
      return const AccountHttpResponse(
        statusCode: 200,
        body: {
          'accessToken': 'rotated',
          'refreshToken': 'rotated-refresh',
          'userId': 'u',
          'deviceId': 'source',
        },
      );
    }
    if (request.path == '/v1/auth/login') {
      if (revokedLogin && request.body?['deviceId'] == 'source') {
        return const AccountHttpResponse(
          statusCode: 403,
          body: {'code': 'DEVICE_REVOKED'},
        );
      }
      if (revokedLogin && request.body?['deviceId'] == null) {
        return const AccountHttpResponse(
          statusCode: 200,
          body: {
            'enrollment': {
              'enrollmentToken': 'enrollment',
              'enrollmentChallenge': 'challenge',
            },
          },
        );
      }
      return const AccountHttpResponse(
        statusCode: 200,
        body: {
          'tokens': {
            'accessToken': 'new',
            'refreshToken': 'new-refresh',
            'userId': 'new-user',
            'deviceId': 'new-device',
          },
        },
      );
    }
    if (request.method == 'GET') {
      return AccountHttpResponse(
        statusCode: 200,
        body: [
          {
            'deviceId': 'source',
            'role': role,
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
    }
    if (!started.isCompleted) started.complete();
    await gate?.future;
    if (response == 0) throw StateError('response lost');
    return AccountHttpResponse(
      statusCode: response,
      body: response == 403 ? {'code': 'AUTH_FORBIDDEN'} : null,
    );
  }
}

class _SessionUi implements AuthenticatedSessionController {
  int invalidations = 0;
  @override
  void afterConfirmedSelfUnpair() => invalidations++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    '204 for the current Source clears only matching session and association',
    () async {
      final store = _Tokens();
      final association = _Association();
      final server = _Transport();
      final facade = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      final result = await facade.removeCurrentSource('password', 'stable-key');
      expect(result, SourceSelfUnpairOutcome.success);
      final request = server.requests.last;
      expect(request.path, '/v1/devices/source');
      expect(request.method, 'DELETE');
      expect(request.headers['authorization'], 'Bearer a');
      expect(request.headers['Idempotency-Key'], 'stable-key');
      expect(request.body, {'password': 'password'});
      expect(store.value, isNull);
      expect(association.value, isNull);
    },
  );
  for (final response in [0, 401, 403, 200]) {
    test(
      'response $response does not claim success or erase identity',
      () async {
        final store = _Tokens();
        final association = _Association();
        final server = _Transport()..response = response;
        final facade = AccountSessionFacade(
          gateway: HttpAccountApiGateway(server),
          tokenStore: store,
          associationStore: association,
        );
        expect(
          await facade.removeCurrentSource('password', 'key'),
          response == 403
              ? SourceSelfUnpairOutcome.denied
              : SourceSelfUnpairOutcome.uncertain,
        );
        expect(store.value, same(_tokens));
        expect(association.value!.deviceId, 'source');
      },
    );
  }
  test(
    'controller reports unavailable for Main without deleting or clearing identity',
    () async {
      final store = _Tokens();
      final association = _Association();
      final originalAssociation = association.value;
      final server = _Transport()..role = 'MAIN';
      final facade = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      var successCalls = 0;
      final controller = SourceSelfUnpairController(
        facade,
        const Stream<int>.empty(),
        onSuccess: () => successCalls++,
        nextKey: () => 'key',
      );
      expect(await controller.remove('password'), isFalse);
      expect(controller.state.error, SourceSelfUnpairError.unavailable);
      expect(
        server.requests.where((request) => request.method == 'DELETE'),
        isEmpty,
      );
      expect(store.value, same(_tokens));
      expect(association.value, same(originalAssociation));
      expect(successCalls, 0);
      controller.dispose();
    },
  );
  test(
    'non-source and changed session never clear or remove another device',
    () async {
      final store = _Tokens();
      final association = _Association();
      final server = _Transport()..role = 'MAIN';
      final facade = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      expect(
        await facade.removeCurrentSource('password', 'key'),
        SourceSelfUnpairOutcome.unavailable,
      );
      expect(server.requests.where((r) => r.method == 'DELETE'), isEmpty);
      server.role = 'SOURCE';
      server.gate = Completer<void>();
      final pending = facade.removeCurrentSource('password', 'key');
      await server.started.future;
      const newer = AccountTokenSet(
        accessToken: 'b',
        refreshToken: 's',
        userId: 'other',
        deviceId: 'other',
      );
      store.value = newer;
      server.gate!.complete();
      expect(await pending, SourceSelfUnpairOutcome.superseded);
      expect(store.value, same(newer));
      expect(association.value!.deviceId, 'source');
    },
  );
  test('same epoch token refresh is cleaned after confirmed revoke', () async {
    final store = _Tokens();
    final association = _Association();
    final server = _Transport()..gate = Completer<void>();
    final facade = AccountSessionFacade(
      gateway: HttpAccountApiGateway(server),
      tokenStore: store,
      associationStore: association,
    );
    final pending = facade.removeCurrentSource('password', 'key');
    await server.started.future;
    await facade.refresh();
    expect(store.value!.accessToken, 'rotated');
    server.gate!.complete();
    expect(await pending, SourceSelfUnpairOutcome.success);
    expect(store.value, isNull);
    expect(association.value, isNull);
  });

  test(
    'new login during association cleanup never restores old association',
    () async {
      final store = _Tokens();
      final association = _Association()..clearGate = Completer<void>();
      final server = _Transport();
      final facade = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      final pending = facade.removeCurrentSource('password', 'key');
      await association.clearStarted.future;
      final login = facade.login(
        const AccountCredentials(
          email: 'new@example.com',
          password: 'password',
        ),
        deviceId: 'new-device',
      );
      association.clearGate!.complete();
      expect(await pending, SourceSelfUnpairOutcome.superseded);
      await login;
      expect(store.value!.userId, 'new-user');
      expect(association.value!.userId, 'new-user');
      expect(association.value!.deviceId, 'new-device');
    },
  );

  test(
    'cleanup failure restores association and does not claim success',
    () async {
      final store = _Tokens()..failClear = true;
      final association = _Association();
      final facade = AccountSessionFacade(
        gateway: HttpAccountApiGateway(_Transport()),
        tokenStore: store,
        associationStore: association,
      );
      expect(
        await facade.removeCurrentSource('password', 'key'),
        SourceSelfUnpairOutcome.cleanup,
      );
      expect(store.value, same(_tokens));
      expect(association.value!.deviceId, 'source');
      store.failClear = false;
      expect(
        await facade.finishConfirmedSelfUnpairCleanup(),
        SourceSelfUnpairOutcome.success,
      );
      expect(store.value, isNull);
      expect(association.value, isNull);
    },
  );
  test(
    'confirmed cleanup retry uses no second DELETE and preserves foreign association',
    () async {
      final store = _Tokens()..failClear = true;
      final association = _Association()
        ..value = const AccountDeviceAssociation(
          'other@example.com',
          'other',
          'other-device',
        );
      final server = _Transport();
      final account = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      final transitions = StreamController<int>.broadcast(sync: true);
      addTearDown(transitions.close);
      var invalidations = 0;
      final controller = SourceSelfUnpairController(
        account,
        transitions.stream,
        nextKey: () => 'stable',
        onSuccess: () => invalidations++,
      );
      addTearDown(controller.dispose);
      expect(await controller.remove('password'), isFalse);
      expect(controller.state.error, SourceSelfUnpairError.cleanup);
      final count = server.requests.length;
      expect(await controller.remove('password'), isFalse);
      expect(server.requests, hasLength(count));
      store.failClear = false;
      expect(await controller.retryCleanup(), isTrue);
      expect(server.requests, hasLength(count));
      expect(association.value!.deviceId, 'other-device');
      expect(store.value, isNull);
      expect(invalidations, 1);
    },
  );

  test(
    'restart recovery requires verified revoked login and preserves association',
    () async {
      final store = _Tokens()..failClear = true;
      final association = _Association();
      final server = _Transport();
      final first = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      expect(
        await first.removeCurrentSource('password', 'key'),
        SourceSelfUnpairOutcome.cleanup,
      );
      store.failClear = false;
      final restarted = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
        associationStore: association,
      );
      const credentials = AccountCredentials(
        email: 'a@example.com',
        password: 'password',
      );
      expect(
        await restarted.loginForRevokedDeviceEnrollment(credentials),
        isA<AccountFailureResult<LoginOutcome>>(),
      );
      server.revokedLogin = true;
      final revoked = await restarted.login(credentials);
      expect(
        (revoked as AccountFailureResult<LoginOutcome>).failure.code,
        AccountFailureCode.deviceRevoked,
      );
      expect(association.value!.deviceId, 'source');
      final recovery = await restarted.loginForRevokedDeviceEnrollment(
        credentials,
      );
      expect(
        (recovery as AccountSuccess<LoginOutcome>).value,
        isA<EnrollmentRequiredLogin>(),
      );
      expect(server.requests.last.body!.containsKey('deviceId'), isFalse);
      expect(association.value!.deviceId, 'source');
      expect(store.value, same(_tokens));
    },
  );
  test('changed association invalidates revoked-device recovery', () async {
    final store = _Tokens();
    final association = _Association();
    final server = _Transport()..revokedLogin = true;
    final facade = AccountSessionFacade(
      gateway: HttpAccountApiGateway(server),
      tokenStore: store,
      associationStore: association,
    );
    const credentials = AccountCredentials(
      email: 'a@example.com',
      password: 'password',
    );
    await facade.login(credentials);
    final count = server.requests.length;
    association.value = const AccountDeviceAssociation(
      'a@example.com',
      'other',
      'other-device',
    );
    expect(
      await facade.loginForRevokedDeviceEnrollment(credentials),
      isA<AccountFailureResult<LoginOutcome>>(),
    );
    expect(server.requests, hasLength(count));
    expect(association.value!.deviceId, 'other-device');
  });

  test(
    'provider keeps success visible and cancellation does not call server',
    () async {
      final store = _Tokens();
      final association = _Association();
      final server = _Transport();
      final sessionUi = _SessionUi();
      final container = ProviderContainer(
        overrides: [
          authenticatedSessionControllerProvider.overrideWithValue(sessionUi),
          accountSessionFacadeProvider.overrideWithValue(
            AccountSessionFacade(
              gateway: HttpAccountApiGateway(server),
              tokenStore: store,
              associationStore: association,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        sourceSelfUnpairControllerProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final controller = container.read(sourceSelfUnpairControllerProvider);
      controller.cancel();
      expect(server.requests, isEmpty);
      expect(await controller.remove('password'), isTrue);
      expect(controller.state.success, isTrue);
      expect(controller.state.invalidated, isFalse);
      expect(sessionUi.invalidations, 1);
    },
  );
}
