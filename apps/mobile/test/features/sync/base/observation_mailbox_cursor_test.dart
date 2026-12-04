import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const user = '11111111-1111-4111-8111-111111111111';
  const otherUser = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const device = '22222222-2222-4222-8222-222222222222';
  const otherDevice = '33333333-3333-4333-8333-333333333333';
  late Database db;
  late SyncPersistenceDao dao;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: AppDatabase.schemaVersion,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    dao = SyncPersistenceDao.forDatabase(db);
  });
  tearDown(() => db.close());

  test(
    'owner-scoped CAS preserves revision across clear and rejects stale writers',
    () async {
      Future<bool> set(
        String owner,
        String target,
        int expected,
        String? next,
      ) => dao.compareAndSetObservationCursor(
        userId: owner,
        deviceId: target,
        expectedRevision: expected,
        nextCursor: next,
        beforeCommit: () async {},
        admissionCurrent: () => true,
      );
      expect(await dao.observationMailboxCursor(user, device), (
        cursor: null,
        revision: 0,
      ));
      expect(await set(user, device, 0, 'first'), isTrue);
      expect(await set(user, otherDevice, 0, 'device'), isTrue);
      expect(await set(otherUser, device, 0, 'account'), isTrue);
      expect(await set(user, device, 0, 'stale'), isFalse);
      await expectLater(set(user, device, 1, 'first'), throwsStateError);
      expect(await set(user, device, 1, null), isTrue);
      expect(await dao.observationMailboxCursor(user, device), (
        cursor: null,
        revision: 2,
      ));
      expect(await set(user, device, 0, 'stale'), isFalse);
      expect(await set(user, device, 1, 'stale'), isFalse);
      expect(await dao.observationMailboxCursor(user, otherDevice), (
        cursor: 'device',
        revision: 1,
      ));
      expect(await dao.observationMailboxCursor(otherUser, device), (
        cursor: 'account',
        revision: 1,
      ));
    },
  );
  test('pending async precheck cannot overwrite a newer cursor', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    final pending = dao.compareAndSetObservationCursor(
      userId: user,
      deviceId: device,
      expectedRevision: 0,
      nextCursor: 'stale',
      beforeCommit: () async {
        await db.query('observation_mailbox_cursor');
        entered.complete();
        await release.future;
      },
      admissionCurrent: () => true,
    );
    await entered.future;
    // Another admission on this same DAO progresses during the precheck.
    expect(
      await dao
          .compareAndSetObservationCursor(
            userId: user,
            deviceId: device,
            expectedRevision: 0,
            nextCursor: 'newer',
            beforeCommit: () async {},
            admissionCurrent: () => true,
          )
          .timeout(const Duration(seconds: 2)),
      isTrue,
    );
    release.complete();
    expect(await pending, isFalse);
    expect(await dao.observationMailboxCursor(user, device), (
      cursor: 'newer',
      revision: 1,
    ));
  });
  for (final failAt in [1, 2]) {
    for (final throws in [false, true]) {
      test('cursor insert guard $failAt throws=$throws rolls back', () async {
        var checks = 0;
        await expectLater(
          dao.compareAndSetObservationCursor(
            userId: user,
            deviceId: device,
            expectedRevision: 0,
            nextCursor: 'page',
            beforeCommit: () async {},
            admissionCurrent: () {
              if (++checks != failAt) return true;
              if (throws) throw StateError('session changed');
              return false;
            },
          ),
          throwsStateError,
        );
        expect(await dao.observationMailboxCursor(user, device), (
          cursor: null,
          revision: 0,
        ));
      });
      test('cursor reset guard $failAt throws=$throws rolls back', () async {
        await dao.compareAndSetObservationCursor(
          userId: user,
          deviceId: device,
          expectedRevision: 0,
          nextCursor: 'page',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        );
        var checks = 0;
        await expectLater(
          dao.compareAndSetObservationCursor(
            userId: user,
            deviceId: device,
            expectedRevision: 1,
            nextCursor: null,
            beforeCommit: () async {},
            admissionCurrent: () {
              if (++checks != failAt) return true;
              if (throws) throw StateError('session changed');
              return false;
            },
          ),
          throwsStateError,
        );
        expect(await dao.observationMailboxCursor(user, device), (
          cursor: 'page',
          revision: 1,
        ));
      });
    }
  }
  test(
    'late session guard rollback and invalid cursors leave state unchanged',
    () async {
      var checks = 0;
      await expectLater(
        dao.compareAndSetObservationCursor(
          userId: user,
          deviceId: device,
          expectedRevision: 0,
          nextCursor: 'page',
          beforeCommit: () async {
            await db.query('observation_mailbox_cursor');
          },
          admissionCurrent: () => ++checks < 2,
        ),
        throwsStateError,
      );
      expect(await dao.observationMailboxCursor(user, device), (
        cursor: null,
        revision: 0,
      ));
      for (final cursor in ['', 'x' * 513]) {
        await expectLater(
          dao.compareAndSetObservationCursor(
            userId: user,
            deviceId: device,
            expectedRevision: 0,
            nextCursor: cursor,
            beforeCommit: () async {},
            admissionCurrent: () => true,
          ),
          throwsArgumentError,
        );
      }
    },
  );
  test(
    'v13 upgrade creates isolated cursor without altering other consumer',
    () async {
      final old = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: 13,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(old.close);
      expect(
        await old.rawQuery(
          "SELECT name FROM sqlite_master WHERE name='observation_mailbox_cursor'",
        ),
        isEmpty,
      );
      await old.insert('server_identity', {
        'user_id': user,
        'device_id': device,
        'created_at': 1,
      });
      await old.insert('mailbox_cursor', {
        'user_id': user,
        'device_id': device,
        'cursor': 'generic',
        'sequence': 3,
        'updated_at': 1,
      });
      await AppDatabase.instance.upgradeTables(old, 13, 14);
      expect(await old.query('observation_mailbox_cursor'), isEmpty);
      expect((await old.query('mailbox_cursor')).single['cursor'], 'generic');
    },
  );
  test('explicit resetDatabase removes cursor', () async {
    expect(
      await dao.compareAndSetObservationCursor(
        userId: user,
        deviceId: device,
        expectedRevision: 0,
        nextCursor: 'page',
        beforeCommit: () async {},
        admissionCurrent: () => true,
      ),
      isTrue,
    );
    await AppDatabase.instance.resetDatabase(db);
    expect(await dao.observationMailboxCursor(user, device), (
      cursor: null,
      revision: 0,
    ));
    // The stale worker captured revision zero before reset. The required
    // session-generation guard, not the reset revision, prevents ABA.
    const generation = 1;
    const capturedGeneration = 0;
    await expectLater(
      dao.compareAndSetObservationCursor(
        userId: user,
        deviceId: device,
        expectedRevision: 0,
        nextCursor: 'stale',
        beforeCommit: () async {},
        admissionCurrent: () => generation == capturedGeneration,
      ),
      throwsStateError,
    );
    expect(await dao.observationMailboxCursor(user, device), (
      cursor: null,
      revision: 0,
    ));
  });
}
