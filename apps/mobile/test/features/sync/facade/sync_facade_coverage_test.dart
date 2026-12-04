import 'package:mirrorline/features/sync/service/native_event_ingress_service.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/service/notification_relay_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';
import 'package:mirrorline/features/settings/facade/watched_apps_facade.dart';
import 'package:mirrorline/features/settings/ui_service/foreground_notification_consent_controller.dart';
import 'package:mirrorline/features/sync/facade/notification_relay_coordinator.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/pairing/base/peer_dao.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/legacy_pairing_dispatch.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/pairing_socket.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:mirrorline/features/sync/base/outbox/queue_service.dart';
import 'package:mirrorline/features/sync/base/queue_dao.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart'
    show
        SyncFacade,
        syncFacadeProvider,
        SyncRecoveryState,
        SyncRefreshOutcome,
        syncRecoveryStateProvider;
import 'package:mirrorline/features/sync/facade/connection_status_facade.dart';
import 'package:mirrorline/features/sync/facade/verified_product_event.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _DelayedNotificationFacade extends NotificationFacade {
  _DelayedNotificationFacade(Ref ref)
    : super(
        ref: ref,
        logger: Logger(),
        sendOrQueue: (_, _) async => true,
        notify:
            ({required id, required title, required body, payload}) async {},
      );
  Completer<void>? gate;
  Completer<void>? entered;
  @override
  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    Future<void> Function(Map<dynamic, dynamic>)? encryptedRelay,
  }) async {
    if (entered != null && !entered!.isCompleted) entered!.complete();
    await gate?.future;
    await super.handleNativeEvent(
      data,
      id: id,
      now: now,
      encryptedRelay: encryptedRelay,
    );
  }
}

class _CapturedCoordinator implements NotificationRelayCoordinator {
  int calls = 0;
  NotificationRelayFailureKind? failure;
  bool held = false;
  bool inspectionThrows = false;
  Completer<bool>? inspectionGate;
  Completer<void>? inspectionStarted;
  @override
  Future<void> sendCaptured(
    Map<dynamic, dynamic> native, {
    required int expectedGeneration,
  }) async {
    calls++;
    if (failure != null) throw NotificationRelayFailure(failure!);
  }

  @override
  Future<bool> hasRetryableHeld() async {
    if (inspectionStarted != null && !inspectionStarted!.isCompleted) {
      inspectionStarted!.complete();
    }
    if (inspectionThrows) throw StateError('inspection failed');
    return inspectionGate?.future ?? held;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TemporaryPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TemporaryPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _BlockedQueueDao extends QueueDao {
  _BlockedQueueDao({this.failAfterRelease = false, this.failDelete = false});

  final bool failAfterRelease;
  final bool failDelete;
  final started = Completer<void>();
  final secondStarted = Completer<void>();
  final release = Completer<void>();
  var calls = 0;

  @override
  Future<void> deleteExpired(DateTime cutoff) async {
    calls++;
    if (calls > 1) {
      if (!secondStarted.isCompleted) secondStarted.complete();
      await super.deleteExpired(cutoff);
      return;
    }
    await super.deleteExpired(cutoff);
    started.complete();
    await release.future;
    if (failAfterRelease) throw StateError('controlled queue failure');
  }

  @override
  Future<void> delete(int id) async {
    if (failDelete) throw StateError('controlled markSent failure');
    await super.delete(id);
  }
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
    container = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await _settleFacadeStartup();
  });

  tearDown(() async {
    container.dispose();
    await facade.waitForQueueIdle();
    PathProviderPlatform.instance = originalPathProvider;
    await AppDatabase.instance.close();
    await temporaryDirectory.delete(recursive: true);
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test(
    'native relay reports queue boundary and fences stale inspections',
    () async {
      container.dispose();
      SharedPreferences.setMockInitialValues({
        'watched_packages_migrated': true,
        'watched_packages': <String>['example.app'],
      });
      final coordinator = _CapturedCoordinator();
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          notificationRelayCoordinatorProvider.overrideWith(
            (ref) async => coordinator,
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      container.read(nativeEventIngressServiceProvider).start();
      await _settleFacadeStartup();
      await container.read(watchedAppsProvider.notifier).load();
      final consent = container.read(foregroundNotificationConsentProvider);
      void start() => consent.start(
        packageName: 'example.app',
        userId: 'u',
        deviceId: 's',
        peerId: 'm',
        sessionCurrent: () async => true,
      );
      Future<void> emit() async {
        final response = Completer<ByteData?>();
        const codec = StandardMethodCodec();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              'io.github.yildizib.mirrorline/telephony',
              codec.encodeMethodCall(
                MethodCall('onNotification', {
                  'packageName': 'example.app',
                  'id': 'n',
                  'appName': 'a',
                  'title': 'private',
                  'text': 'private',
                  'timestamp': DateTime.now().millisecondsSinceEpoch,
                }),
              ),
              response.complete,
            );
        await response.future;
      }

      Future<void> waitFor(bool Function() condition) async {
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (!condition() && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(condition(), isTrue);
      }

      start();
      coordinator.failure = NotificationRelayFailureKind.notQueued;
      await emit();
      await waitFor(() => consent.notQueued);
      expect(consent.hasHeld, isFalse);
      coordinator.failure = NotificationRelayFailureKind.held;
      coordinator.held = true;
      await emit();
      await waitFor(() => consent.hasHeld);
      expect(consent.notQueued, isTrue);
      coordinator.failure = null;
      coordinator.inspectionThrows = true;
      await emit();
      await waitFor(() => consent.inspectionFailed);
      expect(consent.hasHeld, isFalse);
      coordinator.inspectionThrows = false;
      coordinator.held = false;
      await emit();
      await waitFor(() => !consent.inspectionFailed);
      expect(consent.notQueued, isTrue);
      coordinator.failure = NotificationRelayFailureKind.held;
      coordinator.inspectionThrows = true;
      await emit();
      await waitFor(() => consent.inspectionFailed);
      expect(consent.hasHeld, isFalse);
      coordinator.failure = null;
      coordinator.inspectionThrows = false;
      await emit();
      await waitFor(() => !consent.inspectionFailed);
      coordinator.failure = NotificationRelayFailureKind.held;
      coordinator.inspectionStarted = Completer<void>();
      coordinator.inspectionGate = Completer<bool>();
      final firstInspection = emit();
      await coordinator.inspectionStarted!.future;
      consent.stop();
      start();
      coordinator.inspectionGate!.complete(true);
      await firstInspection;
      // Drain the inspection continuation and bridge catch before asserting.
      await Future<void>(() {});
      expect(consent.failed, isFalse);
      coordinator.inspectionStarted = Completer<void>();
      coordinator.inspectionGate = Completer<bool>();
      final secondInspection = emit();
      await coordinator.inspectionStarted!.future;
      consent.stop();
      start();
      coordinator.inspectionGate!.completeError(StateError('late failure'));
      await secondInspection;
      await Future<void>(() {});
      expect(consent.failed, isFalse);
      coordinator.inspectionGate = null;
      coordinator.held = true;
      await emit();
      await waitFor(() => consent.hasHeld);
      coordinator.failure = NotificationRelayFailureKind.notQueued;
      await emit();
      await waitFor(() => consent.notQueued);
      expect(consent.hasHeld, isTrue);
    },
  );

  test(
    'native notification cannot cross stopped and restarted consent during delayed dispatch or provider',
    () async {
      container.dispose();
      SharedPreferences.setMockInitialValues({
        'watched_packages_migrated': true,
        'watched_packages': <String>['example.app'],
      });
      final providerGate = Completer<NotificationRelayCoordinator?>();
      final providerStarted = Completer<void>();
      late _DelayedNotificationFacade notifications;
      final coordinator = _CapturedCoordinator();
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          notificationFacadeProvider.overrideWith(
            (ref) => notifications = _DelayedNotificationFacade(ref),
          ),
          notificationRelayCoordinatorProvider.overrideWith((ref) {
            if (!providerStarted.isCompleted) providerStarted.complete();
            return providerGate.future;
          }),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      container.read(nativeEventIngressServiceProvider).start();
      await _settleFacadeStartup();
      await container.read(watchedAppsProvider.notifier).load();
      final consent = container.read(foregroundNotificationConsentProvider);
      void start() => consent.start(
        packageName: 'example.app',
        userId: 'u',
        deviceId: 's',
        peerId: 'm',
        sessionCurrent: () async => true,
      );
      Future<void> emit() async {
        final response = Completer<ByteData?>();
        const codec = StandardMethodCodec();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              'io.github.yildizib.mirrorline/telephony',
              codec.encodeMethodCall(
                MethodCall('onNotification', {
                  'packageName': 'example.app',
                  'id': 'n',
                  'appName': 'a',
                  'title': 'private',
                  'text': 'private',
                  'timestamp': DateTime.now().millisecondsSinceEpoch,
                }),
              ),
              response.complete,
            );
        await response.future;
      }

      start();
      notifications =
          container.read(notificationFacadeProvider.notifier)
              as _DelayedNotificationFacade;
      notifications.entered = Completer<void>();
      notifications.gate = Completer<void>();
      final firstNotification = emit();
      await notifications.entered!.future;
      consent.stop();
      start();
      notifications.gate!.complete();
      await firstNotification;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(providerStarted.isCompleted, isFalse);
      expect(coordinator.calls, 0);
      notifications.entered = Completer<void>();
      notifications.gate = null;
      final secondNotification = emit();
      await notifications.entered!.future;
      await providerStarted.future;
      consent.stop();
      start();
      providerGate.complete(coordinator);
      await secondNotification;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(coordinator.calls, 0);
      expect(consent.failed, isFalse);
    },
  );

  test(
    'startup without a session stops machinery and leaves connection offline',
    () async {
      await facade.refresh();

      expect(facade.state, isFalse);
      expect(facade.isConnecting, isFalse);
      expect(facade.socketManagerForTesting, isNull);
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
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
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
    final ingress = container.read(nativeEventIngressFacadeProvider);
    ingress.start((_, _) {});
    addTearDown(ingress.stop);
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
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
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
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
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
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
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
    container = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
      ],
    );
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
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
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
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
        ],
      );
    },
  );

  test('stopAll waits for stale refresh and rejects new refresh', () async {
    container.dispose();
    var block = false;
    final started = Completer<void>();
    final release = Completer<void>();
    container = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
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
    final stopped = facade.stopAll();
    expect(identical(stopped, facade.stopAll()), isTrue);
    expect(await facade.refresh(), SyncRefreshOutcome.unavailable);
    var finished = false;
    stopped.then((_) => finished = true);
    await Future<void>.value();
    expect(finished, isFalse);
    release.complete();
    expect(await refresh, SyncRefreshOutcome.unavailable);
    await stopped;
    expect(facade.socketManagerForTesting, isNull);
  });

  test('stopAll drains in-flight source networking startup', () async {
    container.dispose();
    final port = await _availableLoopbackPort();
    await _storeSourceSession(port: port);
    final started = Completer<void>();
    final release = Completer<void>();
    container = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
        syncFacadeProvider.overrideWith(
          (ref) => SyncFacade(
            ref,
            readSelfDeviceName: () async {
              started.complete();
              await release.future;
              return 'Source';
            },
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await started.future;
    expect(facade.socketManagerForTesting?.isServerMode, isTrue);
    final stopped = facade.stopAll();
    expect(await facade.refresh(), SyncRefreshOutcome.unavailable);
    var complete = false;
    stopped.then((_) => complete = true);
    await Future<void>.value();
    expect(complete, isFalse);
    release.complete();
    await stopped;
    expect(facade.socketManagerForTesting, isNull);
    expect(container.read(connectionStatusProvider).serverRunning, isFalse);
  });

  test('unscoped queued SMS stays held while other types flush', () async {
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
    await QueueService().enqueue(
      MessageTypes.smsIncoming,
      '{"id":"private-sms"}',
    );
    await QueueService().enqueue(MessageTypes.callIncoming, '{"id":"call"}');
    await QueueService().enqueue(MessageTypes.smsStatus, '{"id":"status"}');
    await QueueService().enqueue(
      MessageTypes.smsIncoming,
      '{"id":"other-sms"}',
    );
    await QueueService().enqueue(MessageTypes.smsOutgoing, '{"id":"outgoing"}');
    await QueueService().enqueue(
      MessageTypes.notificationMirrored,
      '{"id":"notification"}',
    );
    container = ProviderContainer();
    facade = container.read(syncFacadeProvider.notifier);
    await facade.refresh();
    final received = <MirrorMessage>[];
    Future<LegacyLanTransportAdapter> connect() async {
      final client = LegacyLanTransportAdapter(onMessage: received.add);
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
      return client;
    }

    final first = await connect();
    await _settleFacadeStartup();
    await facade.waitForQueueIdle();
    await _settleFacadeStartup();
    final expected = [
      MessageTypes.callIncoming,
      MessageTypes.smsStatus,
      MessageTypes.smsOutgoing,
      MessageTypes.notificationMirrored,
    ];
    expect(received.map((item) => item.type), expected);
    final db = await AppDatabase.instance.database;
    var rows = await db.query('offline_queue');
    expect(rows, hasLength(2));
    expect(
      rows.every((row) => row['type'] == MessageTypes.smsIncoming),
      isTrue,
    );
    expect(rows.every((row) => row['retry_count'] == 0), isTrue);
    await first.disconnect();
    await _settleFacadeStartup();
    final second = await connect();
    addTearDown(second.disconnect);
    await _settleFacadeStartup();
    await facade.waitForQueueIdle();
    rows = await db.query('offline_queue');
    expect(rows, hasLength(2));
    expect(
      rows.every((row) => row['type'] == MessageTypes.smsIncoming),
      isTrue,
    );
    expect(rows.every((row) => row['retry_count'] == 0), isTrue);
    expect(received.map((item) => item.type), expected);
  });

  for (final scenario in [
    'dispose',
    'stop',
    'error',
    'write success',
    'write failure',
    'mark failure',
    'replacement',
    'secure invalidation',
  ]) {
    test('source retry drains held queue: $scenario', () async {
      final stopBeforeDispose = scenario == 'stop';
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
      final networkingStopped = Completer<void>();
      final queueDao = _BlockedQueueDao(
        failAfterRelease: scenario == 'error',
        failDelete: scenario == 'mark failure',
      );
      final sendStarted = Completer<void>();
      final sendResult = Completer<bool>();
      final testSend =
          scenario.startsWith('write ') || scenario == 'mark failure';
      final queue = QueueService(dao: queueDao);
      await QueueService().enqueue('test', '{"id":"retained"}');
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          syncFacadeProvider.overrideWith(
            (ref) => SyncFacade(
              ref,
              queue: queue,
              afterNetworkingStopped: () => networkingStopped.complete(),
              sendQueuedMessage: testSend
                  ? (_, _, _) {
                      sendStarted.complete();
                      return sendResult.future;
                    }
                  : null,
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

      final clientDisconnected = Completer<void>();
      final client = LegacyLanTransportAdapter(
        onMessage: (_) {},
        onDisconnected: () {
          if (!clientDisconnected.isCompleted) clientDisconnected.complete();
        },
      );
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
      expect(
        container.read(syncRecoveryStateProvider),
        SyncRecoveryState.normal,
      );
      expect(facade.state, isTrue);
      await queueDao.started.future;
      if (scenario == 'secure invalidation') {
        cancelled = true;
        expect(
          await facade.refresh(),
          SyncRefreshOutcome.secureStorageAccessCancelled,
        );
        queueDao.release.complete();
        await facade.waitForQueueIdle();
        expect(await QueueDao().count(), 1);
        expect(await KeyStore.getPeerKey(), isNotNull);
        container.dispose();
        container = ProviderContainer(
          overrides: [
            nativeProductEventDispatcherProvider.overrideWith(
              (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
            ),
          ],
        );
        return;
      }
      if (scenario == 'replacement') {
        final connectedAgain = Completer<void>();
        final received = Completer<MirrorMessage>();
        final subscription = container.listen<bool>(syncFacadeProvider, (
          previous,
          next,
        ) {
          if (next && previous == false && !connectedAgain.isCompleted) {
            connectedAgain.complete();
          }
        });
        final replacement = LegacyLanTransportAdapter(
          onMessage: (message) {
            if (!received.isCompleted) received.complete(message);
          },
        );
        addTearDown(replacement.disconnect);
        replacement
          ..requireAuthIdentity()
          ..setAuthIdentity(
            peerPublicKeyBase64: sourcePublic,
            localKeyPair: clientKey,
            localDeviceId: 'coverage-source-peer',
            peerDeviceId: 'coverage-source-device',
          );
        expect(
          await replacement.connect(
            InternetAddress.loopbackIPv4.address,
            port,
            SecretKey(List<int>.filled(32, 1)),
          ),
          isTrue,
        );
        await connectedAgain.future;
        expect(queueDao.secondStarted.isCompleted, isFalse);
        queueDao.release.complete();
        await queueDao.secondStarted.future;
        expect((await received.future).type, 'test');
        await facade.waitForQueueIdle();
        expect(await QueueDao().count(), 0);
        subscription.close();
        container.dispose();
        container = ProviderContainer(
          overrides: [
            nativeProductEventDispatcherProvider.overrideWith(
              (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
            ),
          ],
        );
        return;
      }
      if (testSend) {
        queueDao.release.complete();
        await sendStarted.future;
        if (scenario != 'mark failure') {
          await facade.invalidateNormalConnectionWork();
        }
        sendResult.complete(scenario != 'write failure');
        await facade.waitForQueueIdle();
        expect(await QueueDao().count(), scenario == 'write success' ? 0 : 1);
        if (scenario == 'mark failure' || scenario == 'write failure') {
          final db = await AppDatabase.instance.database;
          final row = (await db.query('offline_queue')).single;
          expect(row['retry_count'], 0);
        }
        container.dispose();
        container = ProviderContainer(
          overrides: [
            nativeProductEventDispatcherProvider.overrideWith(
              (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
            ),
          ],
        );
        return;
      }
      if (!stopBeforeDispose) container.dispose();
      var idle = false;
      final stopping = stopBeforeDispose ? facade.stopAll() : null;
      if (stopping != null) {
        expect(identical(stopping, facade.stopAll()), isTrue);
        expect(await facade.refresh(), SyncRefreshOutcome.unavailable);
        expect(identical(stopping, facade.stopAll()), isTrue);
      }
      final drain = (stopping ?? facade.waitForQueueIdle()).then(
        (_) => idle = true,
      );
      if (stopping != null) {
        await clientDisconnected.future;
        await networkingStopped.future;
      }
      await Future<void>.value();
      await Future<void>.value();
      try {
        expect(idle, isFalse);
      } finally {
        queueDao.release.complete();
      }
      await drain;
      expect(idle, isTrue);
      expect(await QueueDao().count(), 1);
      if (stopBeforeDispose) {
        await facade.clearQueue();
        expect(await QueueDao().count(), 0);
        container.dispose();
      }
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
        ],
      );
    });
  }

  test(
    'obsolete socket disconnect cannot invalidate current queue flush',
    () async {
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
      await QueueService().enqueue('test', '{"id":"retained"}');
      final queueDao = _BlockedQueueDao();
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          syncFacadeProvider.overrideWith(
            (ref) => SyncFacade(ref, queue: QueueService(dao: queueDao)),
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      await facade.refresh();
      final obsolete = facade.socketManagerForTesting!;
      await facade.stopAll();
      await facade.refresh();
      expect(identical(facade.socketManagerForTesting, obsolete), isFalse);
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
      await queueDao.started.future;
      obsolete.onDisconnected!();
      queueDao.release.complete();
      expect((await received.future).type, 'test');
      await facade.waitForQueueIdle();
      expect(await QueueDao().count(), 0);
    },
  );

  test(
    'stopAll abandons Main connect without blocking a newer attempt',
    () async {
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
      var captureAttempts = false;
      var calls = 0;
      final oldStarted = Completer<void>();
      final newStarted = Completer<void>();
      final oldResult = Completer<bool>();
      final newResult = Completer<bool>();
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          syncFacadeProvider.overrideWith(
            (ref) => SyncFacade(
              ref,
              readLocalIps: () async => [],
              startDiscovery: () async {},
              connectAttempt: (_, _, _, _) {
                if (!captureAttempts) return Future.value(false);
                calls++;
                if (calls == 1) {
                  oldStarted.complete();
                  return oldResult.future;
                }
                newStarted.complete();
                return newResult.future;
              },
            ),
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      await facade.refresh();
      await _settleFacadeStartup();
      await facade.stopAll();
      captureAttempts = true;
      final oldAttempt = facade.connectForTesting('192.0.2.10', 65431);
      await oldStarted.future;
      expect(facade.isConnecting, isTrue);
      await facade.stopAll();
      expect(facade.isConnecting, isFalse);
      final newAttempt = facade.connectForTesting('192.0.2.10', 65431);
      await newStarted.future;
      oldResult.complete(false);
      expect(await oldAttempt, isFalse);
      expect(facade.isConnecting, isTrue);
      newResult.complete(true);
      expect(await newAttempt, isTrue);
      expect(facade.isConnecting, isFalse);
    },
  );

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
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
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

      expect(facade.socketManagerForTesting, isNotNull);
      expect(facade.socketManagerForTesting!.isServerMode, isTrue);
      expect(container.read(connectionStatusProvider).serverRunning, isTrue);

      await facade.disconnect();

      expect(facade.state, isFalse);
      expect(
        facade.socketManagerForTesting!.isServerMode,
        isTrue,
        reason: 'disconnecting a client must not stop the Source listener',
      );

      await facade.forceReconnect();

      final status = container.read(connectionStatusProvider);
      expect(status.forceConnectActive, isFalse);
      expect(status.discoveryLog.last.message, 'Source device ready.');
      expect(status.discoveryLog.last.isSuccess, isTrue);
      expect(facade.socketManagerForTesting!.isServerMode, isTrue);

      facade.didChangeAppLifecycleState(AppLifecycleState.paused);
      facade.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _settleFacadeStartup();
      expect(facade.socketManagerForTesting!.isServerMode, isTrue);

      await facade.stopAll();

      expect(facade.socketManagerForTesting, isNull);
      expect(container.read(connectionStatusProvider).serverRunning, isFalse);
    },
  );

  test('pairing socket dispatches request, ack and disconnect', () async {
    container.dispose();
    final requests = <Map<String, dynamic>>[];
    final addresses = <String?>[];
    final acknowledgements = <Map<String, dynamic>>[];
    final disconnects = <PairingSocket>[];
    container = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
        legacyPairingDispatchProvider.overrideWithValue(
          LegacyPairingDispatch(
            onRequest: (payload, {liveRemoteAddress}) async {
              requests.add(payload);
              addresses.add(liveRemoteAddress);
            },
            onAck: acknowledgements.add,
            onDisconnected: disconnects.add,
          ),
        ),
      ],
    );
    facade = container.read(syncFacadeProvider.notifier);
    await _settleFacadeStartup();
    final port = await _availableLoopbackPort();
    await _storeSourceSession(port: port);
    await facade.refresh();
    final socket = facade.socketManagerForTesting!;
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
      await client.sendMessage(MessageTypes.pairingRequest, {'id': 'request'}),
      isTrue,
    );
    expect(
      await client.sendMessage(MessageTypes.pairingAck, {'id': 'ack'}),
      isTrue,
    );
    await _settleFacadeStartup();
    expect(requests, [
      {'id': 'request'},
    ]);
    expect(addresses, [InternetAddress.loopbackIPv4.address]);
    expect(acknowledgements, [
      {'id': 'ack'},
    ]);
    await client.disconnect();
    await _settleFacadeStartup();
    expect(disconnects, [same(socket)]);
  });

  test(
    'pairing bootstrap connection cannot flush a trusted-session queue',
    () async {
      final port = await _availableLoopbackPort();
      await _storeSourceSession(port: port);
      await facade.refresh();
      expect(facade.socketManagerForTesting!.isServerMode, isTrue);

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
      container.dispose();
      final productEvents = <VerifiedProductEvent>[];
      container = ProviderContainer(
        overrides: [
          nativeProductEventDispatcherProvider.overrideWith(
            (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
          ),
          verifiedProductEventDispatcherProvider.overrideWith(
            (_) =>
                (event) async => productEvents.add(event),
          ),
        ],
      );
      facade = container.read(syncFacadeProvider.notifier);
      await _settleFacadeStartup();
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
      DateTime? controlledSendTime;
      final client = LegacyLanTransportAdapter(
        sendClock: () => controlledSendTime ?? DateTime.now(),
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
      controlledSendTime = DateTime.now().add(const Duration(seconds: 1));
      expect(
        await client.sendMessage(MessageTypes.callIncoming, {
          'id': 'verified-product',
        }),
        isTrue,
      );
      await _settleFacadeStartup();
      expect(productEvents, hasLength(1));
      expect(
        await client.sendMessage(MessageTypes.callIncoming, {
          'id': 'equal-time',
        }),
        isTrue,
      );
      await _settleFacadeStartup();
      expect(productEvents, hasLength(2));
      // Sequence and message ID remain fresh; only the authenticated timestamp
      // is older, so SyncFacade's replay boundary must reject this frame.
      controlledSendTime = controlledSendTime.subtract(
        const Duration(milliseconds: 1),
      );
      expect(
        await client.sendMessage(MessageTypes.callIncoming, {
          'id': 'older-time',
        }),
        isTrue,
      );
      await _settleFacadeStartup();
      expect(productEvents, hasLength(2));
      expect(productEvents.map((event) => event.payload['id']), [
        'verified-product',
        'equal-time',
      ]);
      expect(productEvents.first.kind, VerifiedProductKind.call);
      expect(productEvents.first.type, MessageTypes.callIncoming);
      expect(productEvents.first.payload['id'], 'verified-product');
      expect(productEvents.first.messageId, isNotEmpty);
      expect(productEvents.first.encryptedPayload, isNotEmpty);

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
    expect(facade.socketManagerForTesting, isNotNull);
    expect(facade.socketManagerForTesting!.isServerMode, isTrue);
    expect(container.read(connectionStatusProvider).serverRunning, isTrue);

    await facade.stopAll();

    expect(facade.socketManagerForTesting, isNull);
    expect(container.read(connectionStatusProvider).serverRunning, isFalse);
  });

  test(
    'source network-change event rejects invalid local IP without stopping listener',
    () async {
      final port = await _availableLoopbackPort();
      await _storeSourceSession(port: port);
      await facade.refresh();
      final ingress = container.read(nativeEventIngressFacadeProvider);
      ingress.start((_, _) {});
      addTearDown(ingress.stop);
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

      expect(facade.socketManagerForTesting?.isServerMode, isTrue);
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
