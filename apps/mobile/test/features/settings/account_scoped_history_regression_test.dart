import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late SyncPersistenceDao dao;
  final now = DateTime.utc(2026, 10, 1);
  const a = '11111111-1111-4111-8111-111111111111';
  const b = '22222222-2222-4222-8222-222222222222';
  const device = '33333333-3333-4333-8333-333333333333';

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

  Future<void> insert(String id, String? owner, DateTime time) async {
    final timestamp = time.millisecondsSinceEpoch;
    await db.insert('notification_event', {
      'id': id,
      'native_id': '',
      'package_name': '',
      'encrypted': '',
      'timestamp': timestamp,
      'created_at': timestamp,
      'owner_user_id': owner,
      'owner_device_id': owner == null ? null : device,
    });
  }

  test('A to B to A isolates count, retention, clear and legacy', () async {
    await insert('a-old', a, now.subtract(const Duration(days: 8)));
    await insert('a-recent', a, now);
    await insert('b-old', b, now.subtract(const Duration(days: 8)));
    await insert('legacy', null, now.subtract(const Duration(days: 8)));
    await db.insert('local_history_entry', {
      'encrypted_payload': 'legacy',
      'occurred_at': now.millisecondsSinceEpoch,
    });

    expect(await dao.scopedHistoryRecordCount(a, device), 2);
    expect(await dao.scopedHistoryRecordCount(b, device), 1);
    expect(await dao.scopedHistoryDays(a, device), 30);
    expect(await dao.scopedHistoryDays(b, device), 30);
    await dao.applyScopedHistoryPolicy(a, device, LocalHistoryRetention.days7);
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
    expect(await dao.scopedHistoryRecordCount(b, device), 1);
    expect(await dao.scopedHistoryDays(a, device), 7);
    expect(await dao.scopedHistoryDays(b, device), 30);
    await dao.clearScopedHistory(b, device);
    expect(await dao.scopedHistoryRecordCount(b, device), 0);
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
    expect(
      (await db.query('notification_event')).map((r) => r['id']),
      unorderedEquals(['a-recent', 'legacy']),
    );
    expect(await db.query('local_history_entry'), hasLength(1));
  });

  test('facade resolves the active owner on every A to B to A call', () async {
    await insert('a', a, now);
    await insert('b', b, now);
    final tokens = _MutableSession()..value = _session(a);
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: tokens,
      onChanged: () async {},
    );
    expect(await facade.recordCount(), 1);
    tokens.value = _session(b);
    expect(await facade.recordCount(), 1);
    await facade.clear();
    expect(await facade.recordCount(), 0);
    tokens.value = _session(a);
    expect(await facade.recordCount(), 1);
    expect((await db.query('notification_event')).single['id'], 'a');
  });

  test('facade session change at commit rolls back the clear', () async {
    await insert('a', a, now);
    await insert('b', b, now);
    final tokens = _SwitchingSession(_session(a), _session(b));
    var refreshes = 0;
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: tokens,
      onChanged: () async => refreshes++,
    );
    await expectLater(facade.clear(), throwsStateError);
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
    expect(await dao.scopedHistoryRecordCount(b, device), 1);
    expect(refreshes, 0);
  });

  test('missing session fails closed and sweep preserves history', () async {
    await insert('a', a, now.subtract(const Duration(days: 40)));
    final facade = LocalHistoryFacade(
      dao: dao,
      tokenStore: _NoSession(),
      onChanged: () async {},
    );
    await expectLater(facade.recordCount(), throwsA(anything));
    await expectLater(facade.clear(), throwsA(anything));
    await expectLater(facade.selectDays(7), throwsA(anything));
    await facade.sweep();
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
    expect(await dao.scopedHistoryDays(a, device), 30);
  });

  test('session fence failure rolls back policy and deletion', () async {
    await insert('a-old', a, now.subtract(const Duration(days: 8)));
    await insert('b-old', b, now.subtract(const Duration(days: 8)));
    Future<void> signedOut() async => throw StateError('session changed');
    await expectLater(
      dao.applyScopedHistoryPolicy(
        a,
        device,
        LocalHistoryRetention.days7,
        beforeCommit: signedOut,
      ),
      throwsStateError,
    );
    expect(await dao.scopedHistoryDays(a, device), 30);
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
    expect(await dao.scopedHistoryRecordCount(b, device), 1);
    await expectLater(
      dao.clearScopedHistory(a, device, beforeCommit: signedOut),
      throwsStateError,
    );
    expect(await dao.scopedHistoryRecordCount(a, device), 1);
  });
}

class _NoSession implements AccountTokenStore {
  @override
  Future<AccountTokenSet?> read() async => null;

  @override
  Future<void> clear() async {}

  @override
  Future<void> write(AccountTokenSet tokens) async {}
}

AccountTokenSet _session(String userId) => AccountTokenSet(
  accessToken: 'access-$userId',
  refreshToken: 'refresh-$userId',
  userId: userId,
  deviceId: '33333333-3333-4333-8333-333333333333',
);

class _MutableSession implements AccountTokenStore {
  AccountTokenSet? value;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
}

class _SwitchingSession implements AccountTokenStore {
  _SwitchingSession(this.first, this.second);
  final AccountTokenSet first;
  final AccountTokenSet second;
  int reads = 0;
  @override
  Future<AccountTokenSet?> read() async => reads++ == 0 ? first : second;
  @override
  Future<void> clear() async {}
  @override
  Future<void> write(AccountTokenSet tokens) async {}
}
