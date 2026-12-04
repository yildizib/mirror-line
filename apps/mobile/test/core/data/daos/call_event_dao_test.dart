import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/calls/base/call_event_dao.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakePathProviderPlatform extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProviderPlatform(this._path);
  final String _path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late CallEventDao dao;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp(
      'mirrorline_call_event_dao_test',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    dao = CallEventDao();
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await tempDir.delete(recursive: true);
  });

  CallEvent makeEvent({
    required String id,
    required DateTime timestamp,
    String number = '+15555550100',
  }) {
    return CallEvent(
      id: id,
      direction: 'incoming',
      number: number,
      contactName: 'Test',
      timestamp: timestamp,
      encrypted: '',
      status: 'missed',
      createdAt: timestamp,
    );
  }

  test('correlated update rejects missing and replaced rows', () async {
    final first = DateTime.utc(2026);
    await dao.insert(makeEvent(id: 'same', timestamp: first));
    expect(
      await dao.updateCorrelatedNativeCall(
        id: 'same',
        createdAt: first.millisecondsSinceEpoch,
        associationCurrent: () => true,
        status: 'answered',
      ),
      isTrue,
    );
    await dao.insert(
      makeEvent(id: 'same', timestamp: first.add(const Duration(seconds: 1))),
    );
    expect(
      await dao.updateCorrelatedNativeCall(
        id: 'same',
        createdAt: first.millisecondsSinceEpoch,
        associationCurrent: () => true,
        status: 'ended',
      ),
      isFalse,
    );
    expect((await dao.getById('same'))?.status, 'missed');
    await dao.delete('same');
    expect(
      await dao.updateCorrelatedNativeCall(
        id: 'same',
        createdAt: first.millisecondsSinceEpoch,
        associationCurrent: () => true,
        status: 'ended',
      ),
      isFalse,
    );
  });

  test('guard revoked during insert rolls back the new row', () async {
    final event = makeEvent(id: 'guarded', timestamp: DateTime.utc(2026));
    var checks = 0;
    await expectLater(
      dao.insertGuarded(event, () => ++checks < 4),
      throwsStateError,
    );
    expect(checks, 4);
    expect(await dao.getById('guarded'), isNull);
  });

  test(
    'guard revoked while waiting for the database prevents insertion',
    () async {
      final db = await AppDatabase.instance.database;
      final locked = Completer<void>();
      final release = Completer<void>();
      final holder = db.transaction((txn) async {
        locked.complete();
        await release.future;
      });
      await locked.future;
      final ready = Completer<void>();
      var checks = 0;
      var allowed = true;
      final pending = dao.insertGuarded(
        makeEvent(id: 'waiting', timestamp: DateTime.utc(2026)),
        () {
          checks++;
          if (checks == 2) ready.complete();
          return allowed;
        },
      );
      final failure = expectLater(pending, throwsStateError);
      await ready.future;
      allowed = false;
      release.complete();
      await holder;
      await failure;
      expect(await dao.getById('waiting'), isNull);
    },
  );

  test('getById returns only the exact decrypted call', () async {
    final timestamp = DateTime.utc(2026);
    await dao.insert(makeEvent(id: 'first', timestamp: timestamp));
    await dao.insert(makeEvent(id: 'other', timestamp: timestamp));
    final found = await dao.getById('first');
    expect(found?.id, 'first');
    expect(found?.number, '+15555550100');
    expect(found?.contactName, 'Test');
    expect(await dao.getById('missing'), isNull);
  });

  test('getRecent returns newest-first and respects limit', () async {
    final base = DateTime(2025, 1, 1, 12);
    for (var i = 0; i < 30; i++) {
      await dao.insert(
        makeEvent(
          id: 'c$i',
          timestamp: base.add(Duration(minutes: i)),
        ),
      );
    }

    final recent = await dao.getRecent(limit: 10);
    expect(recent.length, 10);
    expect(recent.first.id, 'c29');
    expect(recent.last.id, 'c20');
  });

  test('getRecent filters by since (today+yesterday)', () async {
    await dao.insert(makeEvent(id: 'old', timestamp: DateTime(2025, 6, 1)));
    await dao.insert(
      makeEvent(id: 'yesterday', timestamp: DateTime(2025, 6, 14, 9)),
    );
    await dao.insert(
      makeEvent(id: 'today', timestamp: DateTime(2025, 6, 15, 8)),
    );

    final since = DateTime(2025, 6, 14);
    final recent = await dao.getRecent(limit: 100, since: since);
    expect(recent.length, 2);
    expect(recent.map((e) => e.id).toList(), ['today', 'yesterday']);
  });

  test('getOlder returns next page after offset', () async {
    final base = DateTime(2025, 1, 1, 12);
    for (var i = 0; i < 50; i++) {
      await dao.insert(
        makeEvent(
          id: 'c$i',
          timestamp: base.add(Duration(minutes: i)),
        ),
      );
    }

    final page1 = await dao.getOlder(limit: 10, offset: 0);
    expect(page1.length, 10);
    expect(page1.first.id, 'c49');
    expect(page1.last.id, 'c40');

    final page2 = await dao.getOlder(limit: 10, offset: 10);
    expect(page2.length, 10);
    expect(page2.first.id, 'c39');
    expect(page2.last.id, 'c30');
  });

  test('getOlder filters by before', () async {
    final base = DateTime(2025, 1, 1, 12);
    for (var i = 0; i < 10; i++) {
      await dao.insert(
        makeEvent(
          id: 'c$i',
          timestamp: base.add(Duration(minutes: i)),
        ),
      );
    }

    final cutoff = base.add(const Duration(minutes: 5));
    final older = await dao.getOlder(limit: 100, offset: 0, before: cutoff);
    expect(older.length, 5);
    expect(older.first.id, 'c4');
    expect(older.last.id, 'c0');
  });

  test('getAll still returns all events (back-compat)', () async {
    final base = DateTime(2025, 1, 1, 12);
    for (var i = 0; i < 5; i++) {
      await dao.insert(
        makeEvent(
          id: 'c$i',
          timestamp: base.add(Duration(minutes: i)),
        ),
      );
    }
    final all = await dao.getAll();
    expect(all.length, 5);
  });
}
