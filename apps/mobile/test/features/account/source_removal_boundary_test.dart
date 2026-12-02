import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui_service/source_removal_controller.dart';

const tokens = AccountTokenSet(
  accessToken: 'token',
  refreshToken: 'refresh',
  userId: 'user',
  deviceId: 'main',
);

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = tokens;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _Server implements AccountHttpTransport {
  bool removed = false;
  bool fail = false;
  final requests = <AccountHttpRequest>[];
  Completer<void>? listGate;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    if (request.method == 'GET') {
      await listGate?.future;
      return AccountHttpResponse(
        statusCode: 200,
        body: [
          {
            'deviceId': 'main',
            'role': 'MAIN',
            'status': 'ACTIVE',
            'displayName': 'Main',
            'createdAt': '2026-01-01T00:00:00Z',
          },
          if (!removed)
            {
              'deviceId': 'source',
              'role': 'SOURCE',
              'status': 'ACTIVE',
              'displayName': 'Phone',
              'createdAt': '2026-01-01T00:00:00Z',
            },
        ],
      );
    }
    if (fail) return const AccountHttpResponse(statusCode: 503);
    removed = true;
    return const AccountHttpResponse(statusCode: 204);
  }
}

void main() {
  test(
    'provider composes the account facade and exposes safe Source views',
    () async {
      final server = _Server();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(
            AccountSessionFacade(
              gateway: HttpAccountApiGateway(server),
              tokenStore: _Tokens(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        sourceRemovalControllerProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final controller = container.read(sourceRemovalControllerProvider);
      await controller.load();
      expect(controller.state.devices!.single.displayName, 'Phone');
      expect(
        controller.state.devices!.single.role,
        RegisteredDeviceRole.source,
      );
    },
  );

  test(
    'failed attempt retries same protected action and refreshes after success',
    () async {
      final server = _Server();
      final store = _Tokens();
      final account = AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
      );
      final transitions = StreamController<int>.broadcast(sync: true);
      addTearDown(transitions.close);
      var refreshed = 0;
      final controller = SourceRemovalController(
        account,
        transitions.stream,
        nextKey: () => 'retry-key',
        onRemoved: () => refreshed++,
      );
      addTearDown(controller.dispose);
      await controller.load();
      final selected = controller.state.devices!.single;
      controller.select(selected);
      server.fail = true;
      expect(await controller.remove('password'), isFalse);
      expect(controller.state.selected, same(selected));
      expect(controller.state.failure!.code, AccountFailureCode.unavailable);
      server.fail = false;
      expect(await controller.remove('password'), isTrue);
      final writes = server.requests
          .where((request) => request.method == 'DELETE')
          .toList();
      expect(writes, hasLength(2));
      for (final request in writes) {
        expect(request.path, '/v1/devices/source');
        expect(request.headers['Idempotency-Key'], 'retry-key');
        expect(request.headers['authorization'], 'Bearer token');
        expect(request.body, {'password': 'password'});
      }
      expect(controller.state.devices, isEmpty);
      expect(controller.state.success, isTrue);
      expect(refreshed, 1);
      expect(store.value, same(tokens));
    },
  );
  test('cancellation and session changes prevent a stale removal', () async {
    final server = _Server();
    final store = _Tokens();
    final transitions = StreamController<int>.broadcast(sync: true);
    addTearDown(transitions.close);
    final controller = SourceRemovalController(
      AccountSessionFacade(
        gateway: HttpAccountApiGateway(server),
        tokenStore: store,
      ),
      transitions.stream,
      nextKey: () => 'key',
    );
    addTearDown(controller.dispose);
    await controller.load();
    final selected = controller.state.devices!.single;
    controller.select(selected);
    controller.cancel();
    expect(await controller.remove('password'), isFalse);
    controller.select(selected);
    server.listGate = Completer<void>();
    final pending = controller.remove('password');
    await Future<void>.delayed(Duration.zero);
    store.value = const AccountTokenSet(
      accessToken: 'other',
      refreshToken: 'other',
      userId: 'other',
      deviceId: 'main',
    );
    transitions.add(1);
    server.listGate!.complete();
    expect(await pending, isFalse);
    expect(controller.state.invalidated, isTrue);
    expect(server.requests.where((r) => r.method == 'DELETE'), isEmpty);
  });
}
