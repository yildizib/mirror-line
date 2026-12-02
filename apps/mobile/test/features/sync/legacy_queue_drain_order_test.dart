import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/pairing/base/peer_dao.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/legacy_lan_transport_adapter.dart';
import 'package:mirrorline/features/sync/base/outbox/queue_service.dart';
import 'package:mirrorline/features/sync/base/queue_dao.dart';
import 'package:mirrorline/features/sync/domain/queue_item.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  for (final throws in [false, true]) {
    test(
      'queue drain ${throws ? 'continues after throw' : 'stops after false'}',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final originalPath = PathProviderPlatform.instance;
        final root = Directory(
          '${Directory.current.path}/coverage/queue-order-test',
        );
        await root.create(recursive: true);
        final directory = await root.createTemp('case_');
        PathProviderPlatform.instance = _PathProvider(directory.path);
        await AppDatabase.instance.database;
        final peerKey = await Ed25519().newKeyPair();
        final peerPublic = base64Encode(
          (await peerKey.extractPublicKey()).bytes,
        );
        await KeyStore.setSelfIdentity(
          id: 'source',
          deviceName: 'Source',
          role: 'source',
        );
        final sourcePublic = await KeyStore.ensureDeviceKeyPair();
        await PeerDao().insert(
          Peer(
            id: 'peer',
            deviceName: 'Peer',
            role: 'source',
            ip: '192.0.2.10',
            port: 0,
            key: 'unused',
            publicKey: peerPublic,
            createdAt: DateTime.utc(2026),
          ),
        );
        final sharedKey = SecretKey(List<int>.filled(32, 1));
        await KeyStore.setPeerKey(sharedKey);
        final dao = QueueDao();
        for (var i = 0; i < 3; i++) {
          await dao.insert(
            QueueItem(
              type: 'test',
              payload: jsonEncode({'id': '$i'}),
              createdAt: DateTime.now().subtract(Duration(seconds: 3 - i)),
            ),
          );
        }
        final calls = <String>[];
        final attempted = Completer<void>();
        final container = ProviderContainer(
          overrides: [
            nativeProductEventDispatcherProvider.overrideWith(
              (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
            ),
            syncFacadeProvider.overrideWith(
              (ref) => SyncFacade(
                ref,
                queue: QueueService(dao: dao),
                sendQueuedMessage: (_, _, payload) async {
                  final id = payload['id'] as String;
                  calls.add(id);
                  if (!attempted.isCompleted) attempted.complete();
                  if (id == '0') {
                    if (throws) throw StateError('controlled write failure');
                    return false;
                  }
                  return true;
                },
              ),
            ),
          ],
        );
        final facade = container.read(syncFacadeProvider.notifier);
        final client = LegacyLanTransportAdapter(onMessage: (_) {});
        try {
          await facade.refresh();
          client
            ..requireAuthIdentity()
            ..setAuthIdentity(
              peerPublicKeyBase64: sourcePublic,
              localKeyPair: peerKey,
              localDeviceId: 'peer',
              peerDeviceId: 'source',
            );
          expect(
            await client.connect(
              InternetAddress.loopbackIPv4.address,
              facade.socketManagerForTesting!.boundPort!,
              sharedKey,
            ),
            isTrue,
          );
          await attempted.future.timeout(const Duration(seconds: 5));
          await facade.waitForQueueIdle();
          final rows = await dao.getAll();
          expect(calls, throws ? ['0', '1', '2'] : ['0']);
          expect(
            rows.map((row) => jsonDecode(row.payload)['id']).toList(),
            throws ? ['0'] : ['0', '1', '2'],
          );
          expect(
            rows.map((row) => row.retryCount).toList(),
            throws ? [1] : [1, 0, 0],
          );
        } finally {
          await client.disconnect();
          container.dispose();
          await facade.waitForQueueIdle();
          PathProviderPlatform.instance = originalPath;
          await AppDatabase.instance.close();
          await directory.delete(recursive: true);
        }
      },
    );
  }
}
