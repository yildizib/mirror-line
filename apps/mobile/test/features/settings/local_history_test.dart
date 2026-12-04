import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _HistoryTokens implements AccountTokenStore {
  static const current = AccountTokenSet(
    accessToken: 'access',
    refreshToken: 'refresh',
    userId: '11111111-1111-4111-8111-111111111111',
    deviceId: '22222222-2222-4222-8222-222222222222',
  );
  @override
  Future<AccountTokenSet?> read() async => current;
  @override
  Future<void> write(AccountTokenSet tokens) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  late Database db;
  late SyncPersistenceDao dao;
  final now = DateTime.utc(2026, 10, 1);

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.instance.configureDatabase,
        onCreate: AppDatabase.instance.createTables,
      ),
    );
    dao = SyncPersistenceDao.forDatabase(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<void> insertHistory(String id, DateTime time) async {
    final timestamp = time.millisecondsSinceEpoch;
    await db.insert('local_history_entry', {
      'encrypted_payload': id,
      'occurred_at': timestamp,
    });
    await db.insert('call_event', {
      'id': id,
      'direction': 'incoming',
      'number': '',
      'timestamp': timestamp,
      'encrypted': '',
      'status': '',
      'created_at': timestamp,
    });
    await db.insert('sms_message', {
      'id': id,
      'thread_id': '',
      'address': '',
      'body': '',
      'encrypted': '',
      'direction': 'incoming',
      'status': '',
      'timestamp': timestamp,
      'created_at': timestamp,
    });
    await db.insert('notification_event', {
      'id': id,
      'native_id': '',
      'package_name': '',
      'encrypted': '',
      'timestamp': timestamp,
      'created_at': timestamp,
    });
  }

  const tables = [
    'local_history_entry',
    'call_event',
    'sms_message',
    'notification_event',
  ];

  test('count does not load keys or decrypt history', () async {
    final readOnlyDao = SyncPersistenceDao.forDatabase(
      db,
      keyLoader: () async => throw StateError('Key access is not allowed'),
      decrypt: (_, _) async => throw StateError('Decryption is not allowed'),
    );
    await insertHistory('synthetic', now);
    expect(await readOnlyDao.historyRecordCount(), 4);
    for (final table in tables) {
      await db.delete(table);
      expect(await readOnlyDao.historyRecordCount(), 3 - tables.indexOf(table));
    }
  });

  for (final policy in LocalHistoryRetention.values) {
    test(
      '${policy.days}-day policy purges each table at the boundary',
      () async {
        expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
        expect(await dao.historyRecordCount(), 0);
        final cutoff = now.subtract(Duration(days: policy.days));
        await insertHistory(
          'old',
          cutoff.subtract(const Duration(milliseconds: 1)),
        );
        await insertHistory('boundary', cutoff);
        await insertHistory(
          'recent',
          cutoff.add(const Duration(milliseconds: 1)),
        );
        expect(await dao.historyRecordCount(), 12);
        expect(await dao.applyHistoryPolicy(policy), 8);
        expect(await dao.historyRecordCount(), 4);
        expect(await dao.historyPolicy(), policy);
        for (final table in tables) {
          final rows = await db.query(table);
          expect(rows, hasLength(1), reason: table);
          expect(
            rows.single[table == 'local_history_entry'
                ? 'encrypted_payload'
                : 'id'],
            'recent',
            reason: table,
          );
        }
        expect(await dao.cleanupHistory(), 0);
      },
    );
  }

  test(
    'clear preserves pairing, mailbox, replay, identity and policy',
    () async {
      await insertHistory('recent', now);
      await dao.setHistoryPolicy(LocalHistoryRetention.days90);
      const user = '11111111-1111-4111-8111-111111111111';
      const device = '22222222-2222-4222-8222-222222222222';
      await dao.saveServerIdentity(user, device);
      await dao.updateMailboxCursor(user, device, 'cursor', 1);
      await db.insert('replay_tombstone', {
        'sender_user_id': user,
        'sender_device_id': device,
        'message_id': 'm',
        'digest': Uint8List(32),
        'accepted_at': now.millisecondsSinceEpoch,
      });
      await db.insert('peer', {
        'id': 'peer',
        'role': 'source',
        'ip': '',
        'port': 1,
        'key': '',
        'created_at': now.millisecondsSinceEpoch,
      });
      await db.insert('offline_queue', {
        'type': 'synthetic',
        'payload': 'queued',
        'created_at': now.millisecondsSinceEpoch,
      });
      await db.insert('device_key_version', {
        'user_id': user,
        'device_id': device,
        'version': 1,
        'signing_public_key': Uint8List(32),
        'encryption_public_key': Uint8List(32),
        'fingerprint': Uint8List(32),
        'status': 'active',
        'created_at': now.millisecondsSinceEpoch,
      });
      await db.insert('relay_envelope', {
        'direction': 'outbox',
        'message_id': 'pending',
        'protocol_version': 1,
        'message_type': 'synthetic',
        'sender_user_id': user,
        'sender_device_id': device,
        'recipient_user_id': user,
        'recipient_device_id': device,
        'sender_key_version': 1,
        'recipient_key_version': 1,
        'nonce': Uint8List(12),
        'ciphertext': Uint8List(16),
        'signature': Uint8List(64),
        'digest': Uint8List(32),
        'replay_recorded_at': now.millisecondsSinceEpoch,
        'created_at': now.millisecondsSinceEpoch,
      });
      expect(await dao.historyRecordCount(), 4);
      expect(await dao.clearHistory(), 4);
      expect(await dao.historyRecordCount(), 0);
      for (final table in tables) {
        expect(await db.query(table), isEmpty, reason: table);
      }
      for (final table in [
        'peer',
        'mailbox_cursor',
        'replay_tombstone',
        'server_identity',
        'offline_queue',
        'device_key_version',
        'relay_envelope',
      ]) {
        expect(await db.query(table), hasLength(1), reason: table);
      }
      expect(await dao.historyPolicy(), LocalHistoryRetention.days90);
    },
  );

  test('failed purge rolls back policy and all history tables', () async {
    await insertHistory('old', now.subtract(const Duration(days: 10)));
    await db.execute('''
      CREATE TRIGGER reject_history_delete BEFORE DELETE ON sms_message
      BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END
    ''');
    await expectLater(
      dao.applyHistoryPolicy(LocalHistoryRetention.days7),
      throwsA(isA<DatabaseException>()),
    );
    expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
    for (final table in tables) {
      expect(await db.query(table), hasLength(1), reason: table);
    }
    await expectLater(dao.clearHistory(), throwsA(isA<DatabaseException>()));
    for (final table in tables) {
      expect(await db.query(table), hasLength(1), reason: table);
    }
  });

  test(
    'explicit device reset clears all history and policy, not identity',
    () async {
      await insertHistory('legacy', now);
      await insertHistory('owned', now);
      await db.update(
        'notification_event',
        {
          'owner_user_id': _HistoryTokens.current.userId,
          'owner_device_id': _HistoryTokens.current.deviceId,
        },
        where: 'id = ?',
        whereArgs: ['owned'],
      );
      await dao.saveServerIdentity(
        _HistoryTokens.current.userId,
        _HistoryTokens.current.deviceId,
      );
      await dao.setHistoryPolicy(LocalHistoryRetention.days7);
      await dao.applyScopedHistoryPolicy(
        _HistoryTokens.current.userId,
        _HistoryTokens.current.deviceId,
        LocalHistoryRetention.days90,
      );
      expect(await dao.resetAllDeviceHistory(), greaterThan(0));
      expect(await dao.historyRecordCount(), 0);
      expect(await dao.historyPolicy(), LocalHistoryRetention.days30);
      expect(await db.query('scoped_history_policy'), isEmpty);
      expect(await db.query('server_identity'), hasLength(1));
    },
  );

  test('device reset facade invokes atomic relay data reset', () async {
    const session = _HistoryTokens.current;
    await dao.saveServerIdentity(session.userId, session.deviceId);
    await db.insert('source_call_sequence', {
      'user_id': session.userId,
      'source_device_id': session.deviceId,
      'peer_device_id': '33333333-3333-4333-8333-333333333333',
      'call_token': Uint8List(32),
      'last_sequence': 1,
    });
    var refreshes = 0;
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: _HistoryTokens(),
      onChanged: () async => refreshes++,
    );
    await facade.resetForDevice();
    expect(await db.query('server_identity'), isEmpty);
    expect(await db.query('source_call_sequence'), isEmpty);
    expect(refreshes, 1);
  });

  test('facade refreshes caches after committed changes only', () async {
    var refreshes = 0;
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: _HistoryTokens(),
      onChanged: () async => refreshes++,
    );
    expect(await facade.days(), 30);
    expect(await facade.recordCount(), 0);
    await facade.selectDays(7);
    expect(refreshes, 0);
    await insertHistory('old', now.subtract(const Duration(days: 8)));
    await db.update(
      'notification_event',
      {
        'owner_user_id': _HistoryTokens.current.userId,
        'owner_device_id': _HistoryTokens.current.deviceId,
      },
      where: 'id = ?',
      whereArgs: ['old'],
    );
    expect(await facade.recordCount(), 1);
    await facade.sweep();
    expect(await facade.recordCount(), 0);
    expect(refreshes, 1);
    await insertHistory('old-again', now.subtract(const Duration(days: 9)));
    await db.update(
      'notification_event',
      {
        'owner_user_id': _HistoryTokens.current.userId,
        'owner_device_id': _HistoryTokens.current.deviceId,
      },
      where: 'id = ?',
      whereArgs: ['old-again'],
    );
    await facade.selectDays(7);
    expect(refreshes, 2);
    await insertHistory('recent', now);
    await db.update(
      'notification_event',
      {
        'owner_user_id': _HistoryTokens.current.userId,
        'owner_device_id': _HistoryTokens.current.deviceId,
      },
      where: 'id = ?',
      whereArgs: ['recent'],
    );
    expect(await facade.recordCount(), 1);
    await facade.clear();
    expect(await facade.recordCount(), 0);
    expect(refreshes, 3);
    await facade.clear();
    expect(refreshes, 3);
  });

  test('controller reads the aggregate through the facade', () async {
    var refreshes = 0;
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: _HistoryTokens(),
      onChanged: () async => refreshes++,
    );
    final container = ProviderContainer(
      overrides: [localHistoryFacadeProvider.overrideWithValue(facade)],
    );
    addTearDown(container.dispose);
    final controller = container.read(settingsControllerProvider);
    expect(await controller.historyRecordCount(), 0);
    await insertHistory('recent', now);
    await db.update(
      'notification_event',
      {
        'owner_user_id': _HistoryTokens.current.userId,
        'owner_device_id': _HistoryTokens.current.deviceId,
      },
      where: 'id = ?',
      whereArgs: ['recent'],
    );
    expect(await controller.historyRecordCount(), 1);
    expect(refreshes, 0);
    await controller.clearHistory();
    expect(await controller.historyRecordCount(), 0);
    expect(refreshes, 1);
  });

  testWidgets(
    'production route selects policy and confirms clear through controller',
    (tester) async {
      final facade = _HistoryFacade();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localHistoryFacadeProvider.overrideWithValue(facade)],
          child: MaterialApp(
            theme: buildMirrorLineTheme(Brightness.light),
            home: const HistorySettingsRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '30 days'))
            .selected,
        isTrue,
      );
      await tester.tap(find.text('90 days'));
      await tester.pumpAndSettle();
      expect(facade.selectedDays, 90);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '90 days'))
            .selected,
        isTrue,
      );
      await tester.ensureVisible(find.text('Clear received notifications'));
      await tester.tap(find.text('Clear received notifications'));
      await tester.pumpAndSettle();
      expect(facade.clears, 0);
      await tester.tap(find.text('Clear', skipOffstage: false));
      await tester.pumpAndSettle();
      expect(facade.clears, 1);
      expect(
        find.text(
          'Received notifications for this account and device were cleared.',
        ),
        findsOneWidget,
      );
    },
  );
}

class _HistoryFacade implements LocalHistoryFacade {
  int selectedDays = 30;
  int clears = 0;

  @override
  Future<int> days() async => selectedDays;

  @override
  Future<int> recordCount() async => 0;

  @override
  Future<void> selectDays(int value) async => selectedDays = value;

  @override
  Future<void> clear() async => clears++;

  @override
  Future<void> sweep() async {}

  @override
  Future<void> resetForDevice() async {}
}
