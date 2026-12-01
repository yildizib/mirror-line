import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/pairing/base/peer_dao.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart'
    show SyncRecoveryState, SyncRefreshOutcome, syncRecoveryStateProvider;
import 'package:mirrorline/features/sync/ui_service/connection_status_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TemporaryPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TemporaryPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temporaryDirectory;
  late Directory temporaryRoot;
  late PathProviderPlatform originalPathProvider;
  late ProviderContainer container;
  late SyncFacade facade;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    originalPathProvider = PathProviderPlatform.instance;
    temporaryRoot = Directory(
      '${Directory.current.path}/coverage/dev3-test-temp',
    );
    await temporaryRoot.create(recursive: true);
    temporaryDirectory = await temporaryRoot.createTemp('sync_facade_');
    PathProviderPlatform.instance = _TemporaryPathProvider(
      temporaryDirectory.path,
    );
    // Complete the singleton database bootstrap before SyncFacade starts its
    // asynchronous refresh, so teardown never races a late WAL initialization.
    await AppDatabase.instance.database;
    container = ProviderContainer();
    facade = container.read(syncFacadeProvider.notifier);
    await _settleFacadeStartup();
  });

  tearDown(() async {
    container.dispose();
    PathProviderPlatform.instance = originalPathProvider;
    await AppDatabase.instance.close();
    await temporaryDirectory.delete(recursive: true);
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test(
    'startup without a session stops machinery and leaves connection offline',
    () async {
      await facade.refresh();

      expect(facade.state, isFalse);
      expect(facade.isConnecting, isFalse);
      expect(facade.socketManager, isNull);
      expect(container.read(connectionStatusProvider).serverRunning, isFalse);
    },
  );

  test('cancelled secure access is latched until an explicit retry', () async {
    container.dispose();
    await KeyStore.setSelfIdentity(
      id: 'preserved-id',
      deviceName: 'Preserved device',
      role: 'main',
    );
    await KeyStore.setPeerKey(SecretKey(List<int>.filled(32, 7)));
    var reads = 0;
    var cancelled = true;
    final releaseRetry = Completer<void>();
    final retryStarted = Completer<void>();
    container = ProviderContainer(
      overrides: [
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            healthInterval: const Duration(milliseconds: 20),
            readPeerKey: () async {
              reads++;
              if (cancelled) {
                throw PlatformException(
                  code: 'Unexpected security result code',
                  message: 'Code: -128, Message: User canceled',
                  details: -128,
                );
              }
              if (!retryStarted.isCompleted) retryStarted.complete();
              await releaseRetry.future;
              return null;
            },
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    expect(
      container.read(syncRecoveryStateProvider),
      SyncRecoveryState.secureStorageAccessCancelled,
    );
    final afterCancel = reads;
    await facade.refresh();
    facade.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await facade.forceReconnect();
    final reply = Completer<ByteData?>();
    const codec = StandardMethodCodec();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'io.github.yildizib.mirrorline/telephony',
          codec.encodeMethodCall(
            const MethodCall('onNetworkChanged', {'localIp': '192.168.1.2'}),
          ),
          reply.complete,
        );
    await reply.future;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(reads, afterCancel);
    expect(await KeyStore.getSelfId(), 'preserved-id');
    expect(await KeyStore.getSelfDeviceName(), 'Preserved device');
    expect(
      await (await KeyStore.getPeerKey())!.extractBytes(),
      List<int>.filled(32, 7),
    );

    await facade.retrySecureStorageAccess();
    expect(
      container.read(syncRecoveryStateProvider),
      SyncRecoveryState.secureStorageAccessCancelled,
    );
    expect(reads, afterCancel + 1);
    cancelled = false;
    final retry = facade.retrySecureStorageAccess();
    final secondRetry = facade.retrySecureStorageAccess();
    await retryStarted.future;
    expect(
      container.read(syncRecoveryStateProvider),
      SyncRecoveryState.retrying,
    );
    expect(reads, afterCancel + 2);
    releaseRetry.complete();
    await Future.wait([retry, secondRetry]);
    expect(container.read(syncRecoveryStateProvider), SyncRecoveryState.normal);
  });

  test(
    'non-cancellation retry read failure stays blocked and can retry',
    () async {
      container.dispose();
      var reads = 0;
      var mode = 0;
      container = ProviderContainer(
        overrides: [
          syncFacadeProvider.overrideWith(
            (ref) => SyncFacade(
              ref,
              healthInterval: const Duration(milliseconds: 20),
              readPeerKey: () async {
                reads++;
                if (mode == 0) {
                  throw PlatformException(
                    code: 'Unexpected security result code',
                    details: -128,
                  );
                }
                if (mode == 1) throw StateError('temporary read failure');
                return null;
              },
            ),
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      await facade.refresh();
      mode = 1;
      await facade.retrySecureStorageAccess();
      expect(
        container.read(syncRecoveryStateProvider),
        SyncRecoveryState.recoveryFailed,
      );
      final failedReads = reads;
      await facade.refresh();
      facade.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(reads, failedReads);
      mode = 2;
      await facade.retrySecureStorageAccess();
      expect(
        container.read(syncRecoveryStateProvider),
        SyncRecoveryState.normal,
      );
    },
  );

  test('exception during retry exits retrying as recoveryFailed', () async {
    container.dispose();
    var cancelled = true;
    var reads = 0;
    container = ProviderContainer(
      overrides: [
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            readPeerKey: () async {
              reads++;
              if (cancelled) {
                throw PlatformException(
                  code: 'Unexpected security result code',
                  details: -128,
                );
              }
              return null;
            },
            readLocalIps: () async => throw StateError('network failure'),
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    cancelled = false;
    await facade.retrySecureStorageAccess();
    expect(
      container.read(syncRecoveryStateProvider),
      SyncRecoveryState.recoveryFailed,
    );
    final failedReads = reads;
    await facade.refresh();
    expect(reads, failedReads);
  });

  test('disposal during retry does not update disposed state', () async {
    container.dispose();
    var cancelled = true;
    var localIpReads = 0;
    final started = Completer<void>();
    final release = Completer<void>();
    container = ProviderContainer(
      overrides: [
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            readLocalIps: () async {
              localIpReads++;
              return [];
            },
            readPeerKey: () async {
              if (cancelled) {
                throw PlatformException(
                  code: 'Unexpected security result code',
                  details: -128,
                );
              }
              started.complete();
              await release.future;
              return null;
            },
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    cancelled = false;
    final retry = facade.retrySecureStorageAccess();
    await started.future;
    container.dispose();
    release.complete();
    await retry;
    expect(localIpReads, 0);
    container = ProviderContainer();
  });

  test(
    'refresh exits without provider access when disposed during read',
    () async {
      container.dispose();
      var block = false;
      final started = Completer<void>();
      final release = Completer<void>();
      container = ProviderContainer(
        overrides: [
          syncFacadeProvider.overrideWith(
            (ref) => SyncFacade(
              ref,
              readPeerKey: () async {
                if (block) {
                  started.complete();
                  await release.future;
                }
                return null;
              },
            ),
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      await _settleFacadeStartup();
      block = true;
      final refresh = facade.refresh();
      await started.future;
      container.dispose();
      release.complete();
      expect(await refresh, SyncRefreshOutcome.unavailable);
      container = ProviderContainer();
    },
  );

  test('source keeps authenticated connection arriving during retry', () async {
    container.dispose();
    final port = await _availableLoopbackPort();
    final clientKey = await Ed25519().newKeyPair();
    final clientPublic = base64Encode(
      (await clientKey.extractPublicKey()).bytes,
    );
    await KeyStore.setSelfIdentity(
      id: 'coverage-source-device',
      deviceName: 'Coverage Source',
      role: 'source',
    );
    final sourcePublic = await KeyStore.ensureDeviceKeyPair();
    await _storeSourceSession(port: port, publicKey: clientPublic);
    var cancelled = true;
    final identityStarted = Completer<void>();
    final releaseIdentity = Completer<void>();
    container = ProviderContainer(
      overrides: [
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            readPeerKey: () async {
              if (cancelled) {
                throw PlatformException(
                  code: 'Unexpected security result code',
                  details: -128,
                );
              }
              return KeyStore.getPeerKey();
            },
            readSelfDeviceName: () async {
              identityStarted.complete();
              await releaseIdentity.future;
              return KeyStore.getSelfDeviceName();
            },
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    cancelled = false;
    final retry = facade.retrySecureStorageAccess();
    await identityStarted.future;
    expect(
      container.read(syncRecoveryStateProvider),
      SyncRecoveryState.retrying,
    );

    final client = LegacyLanTransportAdapter(onMessage: (_) {});
    addTearDown(client.disconnect);
    client
      ..requireAuthIdentity()
      ..setAuthIdentity(
        peerPublicKeyBase64: sourcePublic,
        localKeyPair: clientKey,
        localDeviceId: 'coverage-source-peer',
        peerDeviceId: 'coverage-source-device',
      );
    expect(
      await client.connect(
        InternetAddress.loopbackIPv4.address,
        port,
        SecretKey(List<int>.filled(32, 1)),
      ),
      isTrue,
    );
    await _settleFacadeStartup();
    expect(facade.state, isFalse);
    releaseIdentity.complete();
    await retry;
    expect(container.read(syncRecoveryStateProvider), SyncRecoveryState.normal);
    expect(facade.state, isTrue);
    await _settleFacadeStartup();
  });

  test('main uses retry-configured auth for its first reconnect', () async {
    container.dispose();
    await KeyStore.setSelfIdentity(
      id: 'main-device',
      deviceName: 'Main',
      role: 'main',
    );
    await KeyStore.ensureDeviceKeyPair();
    final remoteKey = await Ed25519().newKeyPair();
    await PeerDao().insert(
      Peer(
        id: 'remote-device',
        deviceName: 'Remote',
        role: 'main',
        ip: '192.0.2.10',
        port: 65431,
        key: 'unused',
        publicKey: base64Encode((await remoteKey.extractPublicKey()).bytes),
        createdAt: DateTime.utc(2026),
      ),
    );
    await KeyStore.setPeerKey(SecretKey(List<int>.filled(32, 1)));
    var cancelled = true;
    var signingKeyReads = 0;
    container = ProviderContainer(
      overrides: [
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            readLocalIps: () async => [],
            startDiscovery: () async {},
            readPeerKey: () async {
              if (cancelled) {
                throw PlatformException(
                  code: 'Unexpected security result code',
                  details: -128,
                );
              }
              return KeyStore.getPeerKey();
            },
            readDeviceKeyPair: () async {
              signingKeyReads++;
              return KeyStore.getDeviceKeyPair();
            },
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    cancelled = false;
    await facade.retrySecureStorageAccess();
    expect(signingKeyReads, 1);
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(
      container.read(connectionStatusProvider).discoveryState,
      isNot(DiscoveryState.idle),
    );
    expect(signingKeyReads, 1);
  });

  test(
    'offline send is queued and clearQueue removes only the pending sync work',
    () async {
      final sent = await facade.sendOrQueue('sms_status', {'id': 'queued-id'});
      expect(sent, isFalse);
      expect(await _queuedItemCount(), 1);

      await facade.clearQueue();

      expect(await _queuedItemCount(), 0);
      expect(facade.state, isFalse);
    },
  );

  test(
    'source session starts a listener and disconnect retains that listener',
    () async {
      await _storeSourceSession();

      await facade.refresh();

      expect(facade.socketManager, isNotNull);
      expect(facade.socketManager!.isServerMode, isTrue);
      expect(container.read(connectionStatusProvider).serverRunning, isTrue);

      await facade.disconnect();

      expect(facade.state, isFalse);
      expect(
        facade.socketManager!.isServerMode,
        isTrue,
        reason: 'disconnecting a client must not stop the Source listener',
      );

      await facade.forceReconnect();

      final status = container.read(connectionStatusProvider);
      expect(status.forceConnectActive, isFalse);
      expect(status.discoveryLog.last.message, 'Source device ready.');
      expect(status.discoveryLog.last.isSuccess, isTrue);
      expect(facade.socketManager!.isServerMode, isTrue);

      facade.didChangeAppLifecycleState(AppLifecycleState.paused);
      facade.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _settleFacadeStartup();
      expect(facade.socketManager!.isServerMode, isTrue);

      await facade.stopAll();

      expect(facade.socketManager, isNull);
      expect(container.read(connectionStatusProvider).serverRunning, isFalse);
    },
  );

  test(
    'pairing bootstrap connection cannot flush a trusted-session queue',
    () async {
      final port = await _availableLoopbackPort();
      await _storeSourceSession(port: port);
      await facade.refresh();
      expect(facade.socketManager!.isServerMode, isTrue);

      await facade.sendOrQueue('sms_status', {'id': 'queued-before-connect'});
      expect(await _queuedItemCount(), 1);

      final client = LegacyLanTransportAdapter(onMessage: (_) {});
      addTearDown(client.disconnect);

      expect(
        await client.connect(
          InternetAddress.loopbackIPv4.address,
          port,
          SecretKey(List<int>.filled(32, 1)),
        ),
        isTrue,
      );
      expect(
        await client.sendMessage('unsupported_coverage_event', {'value': true}),
        isTrue,
      );
      await _settleFacadeStartup();

      await client.disconnect();
      await _settleFacadeStartup();

      expect(facade.state, isFalse);
      expect(
        await _queuedItemCount(),
        1,
        reason: 'bootstrap sockets are not authenticated sync sessions',
      );
    },
  );

  test(
    'authenticated peer receives queued work and can send a payload back',
    () async {
      final port = await _availableLoopbackPort();
      final algorithm = Ed25519();
      final clientKeyPair = await algorithm.newKeyPair();
      final clientPublicKey = base64Encode(
        (await clientKeyPair.extractPublicKey()).bytes,
      );
      await KeyStore.setSelfIdentity(
        id: 'coverage-source-device',
        deviceName: 'Coverage Source',
        role: 'source',
      );
      final sourcePublicKey = await KeyStore.ensureDeviceKeyPair();
      await _storeSourceSession(port: port, publicKey: clientPublicKey);
      await facade.refresh();

      await _insertMalformedQueueItem();
      await facade.sendOrQueue('sms_status', {'id': 'queued-after-auth'});
      expect(await _queuedItemCount(), 2);

      final received = Completer<MirrorMessage>();
      final client = LegacyLanTransportAdapter(
        onMessage: (message) {
          if (!received.isCompleted) received.complete(message);
        },
      );
      addTearDown(client.disconnect);
      client
        ..requireAuthIdentity()
        ..setAuthIdentity(
          peerPublicKeyBase64: sourcePublicKey,
          localKeyPair: clientKeyPair,
          // The Source peer record identifies this remote client. These IDs
          // are bound into the auth transcript and must match on both ends.
          localDeviceId: 'coverage-source-peer',
          peerDeviceId: 'coverage-source-device',
        );

      expect(
        await client.connect(
          InternetAddress.loopbackIPv4.address,
          port,
          SecretKey(List<int>.filled(32, 1)),
        ),
        isTrue,
      );

      final queued = await received.future.timeout(const Duration(seconds: 3));
      expect(queued.type, 'sms_status');
      expect(facade.state, isTrue);
      expect(await _queuedItemCount(), 1);
      expect(await _malformedQueueRetryCount(), 1);

      expect(
        await client.sendMessage('unsupported_authenticated_event', {
          'value': true,
        }),
        isTrue,
      );
      await _settleFacadeStartup();

      await client.disconnect();
      await _settleFacadeStartup();
      expect(facade.state, isFalse);
    },
  );

  test(
    'disconnect and invalidation are safe cancellation paths before a session',
    () async {
      await facade.invalidateNormalConnectionWork();
      await facade.disconnect();
      await facade.invalidateNormalConnectionWork();

      expect(facade.state, isFalse);
      expect(facade.isConnecting, isFalse);
    },
  );

  test(
    'force reconnect reports a terminal user-visible error without a peer',
    () async {
      await facade.forceReconnect();

      final status = container.read(connectionStatusProvider);
      expect(status.forceConnectActive, isFalse);
      expect(status.discoveryLog, isNotEmpty);
      expect(status.discoveryLog.last.isError, isTrue);
      expect(
        status.discoveryLog.last.message,
        contains('No completed remote peer'),
      );
      expect(facade.isConnecting, isFalse);
    },
  );

  test('unpaired main starts a pairing listener and can stop it', () async {
    final port = await _availableLoopbackPort();
    await _storeMainPairingSession(port: port);

    await facade.refresh();

    expect(facade.isSource, isFalse);
    expect(facade.socketManager, isNotNull);
    expect(facade.socketManager!.isServerMode, isTrue);
    expect(container.read(connectionStatusProvider).serverRunning, isTrue);

    await facade.stopAll();

    expect(facade.socketManager, isNull);
    expect(container.read(connectionStatusProvider).serverRunning, isFalse);
  });

  test(
    'source network-change event rejects invalid local IP without stopping listener',
    () async {
      final port = await _availableLoopbackPort();
      await _storeSourceSession(port: port);
      await facade.refresh();
      final codec = const StandardMethodCodec();
      final reply = Completer<ByteData?>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'io.github.yildizib.mirrorline/telephony',
            codec.encodeMethodCall(
              const MethodCall('onNetworkChanged', {'localIp': 'not-an-ip'}),
            ),
            reply.complete,
          );
      expect(codec.decodeEnvelope((await reply.future)!), isNull);
      await _settleFacadeStartup();

      expect(facade.socketManager?.isServerMode, isTrue);
      expect(container.read(connectionStatusProvider).serverRunning, isTrue);
    },
  );
}

Future<int> _queuedItemCount() async {
  final database = await AppDatabase.instance.database;
  return Sqflite.firstIntValue(
        await database.rawQuery('SELECT count(*) FROM offline_queue'),
      ) ??
      0;
}

Future<void> _insertMalformedQueueItem() async {
  final database = await AppDatabase.instance.database;
  await database.insert('offline_queue', {
    'type': 'sms_status',
    'payload': '{invalid-json',
    'retry_count': 0,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });
}

Future<int?> _malformedQueueRetryCount() async {
  final database = await AppDatabase.instance.database;
  final rows = await database.query(
    'offline_queue',
    columns: ['retry_count'],
    where: 'payload = ?',
    whereArgs: ['{invalid-json'],
  );
  return rows.singleOrNull?['retry_count'] as int?;
}

Future<void> _storeSourceSession({int port = 0, String publicKey = ''}) async {
  await PeerDao().insert(
    Peer(
      id: 'coverage-source-peer',
      deviceName: 'Coverage Source',
      role: 'source',
      ip: '192.0.2.10',
      port: port,
      key: 'not-used-by-the-facade',
      publicKey: publicKey,
      createdAt: DateTime.utc(2026),
    ),
  );
  await KeyStore.setPeerKey(SecretKey(List<int>.filled(32, 1)));
}

Future<void> _storeMainPairingSession({required int port}) async {
  await PeerDao().insert(
    Peer(
      id: 'coverage-main-peer',
      deviceName: 'Coverage Main',
      role: 'main',
      ip: 'unknown',
      port: port,
      key: 'not-used-by-the-facade',
      publicKey: '',
      createdAt: DateTime.utc(2026),
    ),
  );
  await KeyStore.setPeerKey(SecretKey(List<int>.filled(32, 1)));
}

Future<int> _availableLoopbackPort() async {
  final reservation = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = reservation.port;
  await reservation.close();
  return port;
}

Future<void> _settleFacadeStartup() async {
  // Connectivity's platform call completes asynchronously after the facade
  // constructor returns. Let it finish before each container is disposed.
  await Future<void>.delayed(const Duration(milliseconds: 100));
}
