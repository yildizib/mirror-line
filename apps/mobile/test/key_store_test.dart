import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
// The plugin exposes its platform seam through this transitive package.
// ignore: depend_on_referenced_packages
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('creates and reuses an isolated 256-bit local database key', () async {
    final first = await KeyStore.ensureLocalDatabaseKey();
    final second = await KeyStore.ensureLocalDatabaseKey();

    expect(await first.extractBytes(), equals(await second.extractBytes()));
    expect((await first.extractBytes()).length, 32);
  });

  test('concurrent initialization returns the persisted key', () async {
    final keys = await Future.wait(
      List.generate(20, (_) => KeyStore.ensureLocalDatabaseKey()),
    );
    final persisted = await KeyStore.getLocalDatabaseKey();
    final bytes = await persisted!.extractBytes();
    expect(bytes, hasLength(32));
    for (final key in keys) {
      expect(await key.extractBytes(), bytes);
    }
  });

  test('overlapping first use waits for the first storage write', () async {
    final previous = FlutterSecureStoragePlatform.instance;
    final storage = ControlledStorage()..delayWrites = true;
    FlutterSecureStoragePlatform.instance = storage;
    addTearDown(() => FlutterSecureStoragePlatform.instance = previous);
    final first = KeyStore.ensureLocalDatabaseKey();
    await storage.writeStarted.future;
    final second = KeyStore.ensureLocalDatabaseKey();
    await Future<void>.delayed(Duration.zero);
    expect(storage.reads, 1);
    expect(storage.writes, 1);
    storage.releaseWrite.complete();
    expect(
      await (await first).extractBytes(),
      await (await second).extractBytes(),
    );
    expect(storage.reads, 2);
    expect(storage.writes, 1);
  });

  test('failed key write permits a subsequent retry', () async {
    final previous = FlutterSecureStoragePlatform.instance;
    final storage = ControlledStorage()..failFirstWrite = true;
    FlutterSecureStoragePlatform.instance = storage;
    addTearDown(() => FlutterSecureStoragePlatform.instance = previous);
    await expectLater(KeyStore.ensureLocalDatabaseKey(), throwsStateError);
    final retry = await KeyStore.ensureLocalDatabaseKey();
    final persisted = await KeyStore.getLocalDatabaseKey();
    expect(await retry.extractBytes(), await persisted!.extractBytes());
    expect(storage.writes, 2);
  });

  test('clear waits for an already started initialization', () async {
    final initializing = KeyStore.ensureLocalDatabaseKey();
    final clearing = KeyStore.clearLocalDatabaseKey();
    await Future.wait([initializing, clearing]);
    expect(await KeyStore.getLocalDatabaseKey(), isNull);
  });

  test('local database key can be cleared independently', () async {
    await KeyStore.ensureLocalDatabaseKey();
    await KeyStore.clearLocalDatabaseKey();

    expect(await KeyStore.getLocalDatabaseKey(), isNull);
  });

  test('self identity remains independent from remote peer identity', () async {
    await KeyStore.setSelfIdentity(
      id: 'local-id',
      deviceName: 'Local Device',
      role: 'source',
    );
    await KeyStore.setPeerId('remote-id');

    expect(await KeyStore.getSelfId(), 'local-id');
    expect(await KeyStore.getSelfDeviceName(), 'Local Device');
    expect(await KeyStore.getSelfRole(), 'source');
    expect(await KeyStore.getPeerId(), 'remote-id');
  });

  test('clearing self identity also clears the local role', () async {
    await KeyStore.setSelfIdentity(
      id: 'local-id',
      deviceName: 'Local Device',
      role: 'main',
    );
    await KeyStore.clearSelfIdentity();

    expect(await KeyStore.getSelfId(), isNull);
    expect(await KeyStore.getSelfDeviceName(), isNull);
    expect(await KeyStore.getSelfRole(), isNull);
  });
}

class ControlledStorage extends FlutterSecureStoragePlatform {
  final values = <String, String>{};
  final writeStarted = Completer<void>();
  final releaseWrite = Completer<void>();
  bool delayWrites = false;
  bool failFirstWrite = false;
  int reads = 0;
  int writes = 0;

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    reads++;
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _write(key, value);
  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    values.remove(key);
  }

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async => values.containsKey(key);
  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async => Map.of(values);
  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    values.clear();
  }

  Future<void> _write(String key, String value) async {
    writes++;
    if (failFirstWrite && writes == 1) throw StateError('write failed');
    if (delayWrites) {
      if (!writeStarted.isCompleted) writeStarted.complete();
      await releaseWrite.future;
    }
    values[key] = value;
  }
}
