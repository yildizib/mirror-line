import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/pairing/base/peer_dao.dart';
import 'package:mirrorline/features/pairing/domain/peer.dart';
import 'package:mirrorline/features/pairing/facade/peer_facade.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _IdentityStore implements PeerIdentityStore {
  String? selfId = 'self';
  String? deviceName = 'Device';
  String? role = 'source';
  String? peerId;
  var peerKeyCleared = false;

  @override
  Future<void> clearPeerId() async => peerId = null;

  @override
  Future<void> clearPeerKey() async => peerKeyCleared = true;

  @override
  Future<String> ensureDeviceKeyPair() async => 'local-public-key';

  @override
  Future<String?> getSelfDeviceName() async => deviceName;

  @override
  Future<String?> getSelfId() async => selfId;

  @override
  Future<String?> getSelfRole() async => role;

  @override
  Future<void> setPeerId(String id) async => peerId = id;

  @override
  Future<void> setPeerKey(SecretKey key) async {}

  @override
  Future<void> setSelfIdentity({
    required String id,
    required String deviceName,
    required String role,
  }) async {
    selfId = id;
    this.deviceName = deviceName;
    this.role = role;
  }

  @override
  Future<void> setSelfRole(String role) async => this.role = role;
}

Peer _peer({
  String id = 'peer',
  String ip = '10.0.0.2',
  String publicKey = 'remote-public',
}) => Peer(
  id: id,
  deviceName: 'Remote',
  role: 'source',
  ip: ip,
  port: 45678,
  key: 'shared-network-key',
  publicKey: publicKey,
  createdAt: DateTime.utc(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<Database> database() => databaseFactory.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppDatabase.schemaVersion,
      onCreate: AppDatabase.instance.createTables,
    ),
  );

  test(
    'connection update persists and active deletion clears trust material',
    () async {
      final db = await database();
      addTearDown(db.close);
      final dao = PeerDao.forDatabase(db);
      final identity = _IdentityStore();
      final facade = PeerFacade(dao: dao, identityStore: identity);
      addTearDown(facade.dispose);
      await facade.initialized;

      final peer = _peer();
      await dao.insert(peer);
      facade.applyUpdate(peer);
      await facade.updateConnectionInfo('10.0.0.9', 4444);

      expect(facade.state!.ip, '10.0.0.9');
      expect((await dao.getPeer())!.port, 4444);
      await facade.deletePeer(facade.state!);

      expect(facade.state, isNull);
      expect(identity.peerId, isNull);
      expect(identity.peerKeyCleared, isTrue);
      expect(await dao.getPeer(), isNull);
    },
  );

  test(
    'local pairing identity fails closed for missing identity fields',
    () async {
      final db = await database();
      addTearDown(db.close);
      final dao = PeerDao.forDatabase(db);
      final identity = _IdentityStore()..selfId = '';
      final facade = PeerFacade(dao: dao, identityStore: identity);
      addTearDown(facade.dispose);
      await dao.insert(_peer(publicKey: ''));
      await facade.initialized;

      expect(await facade.getLocalPairingIdentity(ip: '10.0.0.1'), isNull);
    },
  );

  test(
    'local pairing identity restores role and exposes local key material',
    () async {
      final db = await database();
      addTearDown(db.close);
      final dao = PeerDao.forDatabase(db);
      final identity = _IdentityStore()..role = null;
      await dao.insert(_peer(publicKey: ''));
      final facade = PeerFacade(dao: dao, identityStore: identity);
      addTearDown(facade.dispose);
      await facade.initialized;

      final local = await facade.getLocalPairingIdentity(ip: '10.0.0.1');

      expect(local, isNotNull);
      expect(local!.id, 'self');
      expect(local.role, 'source');
      expect(local.publicKey, 'local-public-key');
      expect(identity.role, 'source');
    },
  );

  test('remote QR replaces self row and refuses a self identity', () async {
    final db = await database();
    addTearDown(db.close);
    final dao = PeerDao.forDatabase(db);
    final identity = _IdentityStore();
    final self = _peer(id: 'self', publicKey: '');
    await dao.insert(self);
    final facade = PeerFacade(dao: dao, identityStore: identity);
    addTearDown(facade.dispose);
    await facade.initialized;
    final key = base64Encode(List<int>.filled(32, 7));

    await facade.createPeerFromQr(
      id: 'self',
      ip: '10.0.0.8',
      port: 45678,
      keyBase64: key,
      role: 'source',
      deviceName: 'Self',
      publicKey: 'local-public-key',
    );
    expect(facade.state!.id, 'self');

    await facade.createPeerFromQr(
      id: 'remote',
      ip: '10.0.0.9',
      port: 45555,
      keyBase64: key,
      role: 'main',
      deviceName: 'Remote',
      publicKey: 'remote-public-key',
    );

    expect(facade.state!.id, 'remote');
    expect(facade.state!.port, 45555);
    expect((await dao.getAllPeers()).map((peer) => peer.id), ['remote']);
    expect(identity.peerId, 'remote');
  });

  test(
    'pairing completion replaces local row with claimed remote address',
    () async {
      final db = await database();
      addTearDown(db.close);
      final dao = PeerDao.forDatabase(db);
      final identity = _IdentityStore();
      await dao.insert(_peer(id: 'self', publicKey: '', ip: 'unknown'));
      final facade = PeerFacade(dao: dao, identityStore: identity);
      addTearDown(facade.dispose);
      await facade.initialized;

      await facade.applyPairedPeer(
        id: 'remote',
        deviceName: 'Remote device',
        publicKey: 'remote-public-key',
        ip: '192.168.1.77',
      );

      expect(facade.state!.id, 'remote');
      expect(facade.state!.ip, '192.168.1.77');
      expect((await dao.getAllPeers()).map((peer) => peer.id), ['remote']);
      expect(identity.peerId, 'remote');
    },
  );
}
