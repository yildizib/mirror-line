import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'signed-out composition returns null without creating a transport',
    () async {
      var transportCreations = 0;
      final container = ProviderContainer(
        overrides: [
          keyLifecycleTokenStoreProvider.overrideWithValue(_TokenStore()),
          keyLifecycleTransportProvider.overrideWith((_) {
            transportCreations++;
            return _Transport();
          }),
        ],
      );
      addTearDown(container.dispose);

      expect(await container.read(keyLifecycleFacadeProvider.future), isNull);
      expect(
        await container.read(keyLifecycleControllerProvider.future),
        isNull,
      );
      expect(transportCreations, 0);
    },
  );

  test(
    'disposing while token-store read is pending creates no transport or controller',
    () async {
      final read = Completer<AccountTokenSet?>();
      var transportCreations = 0;
      final container = ProviderContainer(
        overrides: [
          keyLifecycleTokenStoreProvider.overrideWithValue(
            _TokenStore(null, read),
          ),
          keyLifecycleTransportProvider.overrideWith((_) {
            transportCreations++;
            return _Transport();
          }),
        ],
      );
      final facadeFuture = container.read(keyLifecycleFacadeProvider.future);
      final controllerFuture = container.read(
        keyLifecycleControllerProvider.future,
      );

      container.dispose();
      read.complete(_tokens('user-a', 'device-a', 'late-token'));
      expect(await facadeFuture, isNull);
      expect(await controllerFuture, isNull);

      expect(transportCreations, 0);
    },
  );

  test(
    'changed user or device rejects foreign bearer before gateway call',
    () async {
      for (final foreign in [
        _tokens('user-b', 'device-a', 'foreign-user-token'),
        _tokens('user-a', 'device-b', 'foreign-device-token'),
      ]) {
        FlutterSecureStorage.setMockInitialValues({});
        await _installVault('user-a', 'device-a');
        final store = _TokenStore(
          _tokens('user-a', 'device-a', 'initial-token'),
        );
        final transport = _Transport();
        final container = _container(store, transport);
        final facade = (await container.read(
          keyLifecycleFacadeProvider.future,
        ))!;

        store.value = foreign;
        await expectLater(
          facade.synchronize(),
          throwsA(
            isA<KeyLifecycleException>().having(
              (error) => error.code,
              'code',
              'AUTH_SESSION_EXPIRED',
            ),
          ),
        );
        expect(transport.requests, isEmpty);
        container.dispose();
      }
    },
  );

  test(
    'same identity uses rotated bearer token for lifecycle gateway call',
    () async {
      final record = await _installVault('user-a', 'device-a');
      final store = _TokenStore(_tokens('user-a', 'device-a', 'initial-token'));
      final transport = _Transport()
        ..responseBody = _serverState('user-a', 'device-a', record);
      final container = _container(store, transport);
      addTearDown(container.dispose);
      final facade = (await container.read(keyLifecycleFacadeProvider.future))!;

      store.value = _tokens('user-a', 'device-a', 'rotated-token');
      await facade.synchronize();

      expect(transport.requests, hasLength(1));
      expect(
        transport.requests.single.headers['authorization'],
        'Bearer rotated-token',
      );
    },
  );

  testWidgets('session composition starts scheduling and disposal stops it', (
    tester,
  ) async {
    await _installVault('user-a', 'device-a');
    final record = (await DeviceKeyVault(
      userId: 'user-a',
      deviceId: 'device-a',
    ).read())!;
    final transport = _Transport()
      ..responseBody = _serverState('user-a', 'device-a', record);
    final container = _container(
      _TokenStore(_tokens('user-a', 'device-a', 'token')),
      transport,
    );
    container.listen(keyLifecycleControllerProvider, (_, _) {});
    final controller = await container.read(
      keyLifecycleControllerProvider.future,
    );

    expect(controller, isNotNull);
    await tester.pump();
    await tester.pump();
    final initialRequests = transport.requests.length;
    expect(initialRequests, greaterThanOrEqualTo(1));
    await tester.pump(const Duration(hours: 1));
    await tester.pump();
    final requestsBeforeDispose = transport.requests.length;
    expect(requestsBeforeDispose, greaterThan(initialRequests));
    container.dispose();

    expect(controller!.mounted, isFalse);
    await tester.pump(const Duration(hours: 2));
    expect(transport.requests, hasLength(requestsBeforeDispose));
  });
}

ProviderContainer _container(_TokenStore store, _Transport transport) =>
    ProviderContainer(
      overrides: [
        keyLifecycleTokenStoreProvider.overrideWithValue(store),
        keyLifecycleTransportProvider.overrideWithValue(transport),
      ],
    );

Future<Map<String, Object?>> _installVault(
  String userId,
  String deviceId,
) async {
  final vault = DeviceKeyVault(userId: userId, deviceId: deviceId);
  await vault.installRegisteredKeys(
    signing: await Ed25519().newKeyPairFromSeed(List<int>.filled(32, 7)),
    encryption: await X25519().newKeyPairFromSeed(List<int>.filled(32, 9)),
    activatedAt: DateTime.now(),
  );
  return (await vault.read())!;
}

Map<String, Object?> _serverState(
  String userId,
  String deviceId,
  Map<String, Object?> record,
) => {
  'userId': userId,
  'deviceId': deviceId,
  'activeKeyVersion': 1,
  'keys': (record['keys']! as List)
      .map(
        (key) => DevicePublicKeyVersion.fromJson(
          Map<String, Object?>.from(key as Map),
        ).toJson(),
      )
      .toList(),
  'recoveryRequired': false,
};

AccountTokenSet _tokens(String userId, String deviceId, String accessToken) =>
    AccountTokenSet(
      accessToken: accessToken,
      refreshToken: '$accessToken-refresh',
      userId: userId,
      deviceId: deviceId,
    );

class _TokenStore implements AccountTokenStore {
  _TokenStore([this.value, this.readGate]);

  AccountTokenSet? value;
  final Completer<AccountTokenSet?>? readGate;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<AccountTokenSet?> read() => readGate?.future ?? Future.value(value);

  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
}

class _Transport implements AccountHttpTransport {
  final requests = <AccountHttpRequest>[];
  Map<String, Object?> responseBody = const {};

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    return AccountHttpResponse(statusCode: 200, body: responseBody);
  }
}
