import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_facade.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';

void main() {
  testWidgets('startup and hourly cleanup retry, without overlapping sweeps', (
    tester,
  ) async {
    final dao = _Dao();
    final retention = ReplayRetentionFacade(
      dao: dao,
      interval: const Duration(minutes: 1),
    );
    final container = ProviderContainer(
      overrides: [replayRetentionFacadeProvider.overrideWithValue(retention)],
    );
    container.listen(replayRetentionProvider, (_, _) {});
    retention.start();
    expect(dao.calls, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(dao.calls, 1);
    dao.pending.completeError(StateError('temporary database failure'));
    await tester.pump();
    dao.pending = Completer<int>();
    await tester.pump(const Duration(minutes: 1));
    expect(dao.calls, 2);
    dao.pending.complete(1);
    await tester.pump();
    container.dispose();
    await tester.pump(const Duration(minutes: 2));
    expect(dao.calls, 2);
  });

  test('composition provides a cleanup facade', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(replayRetentionFacadeProvider),
      isA<ReplayRetentionFacade>(),
    );
  });

  testWidgets('history runs at startup and on schedule even if replay fails', (
    tester,
  ) async {
    final dao = _Dao();
    var historyCalls = 0;
    final retention = ReplayRetentionFacade(
      dao: dao,
      interval: const Duration(minutes: 1),
      sweepHistory: () async => historyCalls++,
    );
    retention.start();
    dao.pending.completeError(StateError('replay failure'));
    await tester.pump();
    expect(historyCalls, 1);
    dao.pending = Completer<int>();
    await tester.pump(const Duration(minutes: 1));
    dao.pending.complete(0);
    await tester.pump();
    expect(historyCalls, 2);
    retention.stop();
    await tester.pump(const Duration(minutes: 1));
    expect(historyCalls, 2);
  });
}

class _Dao extends SyncPersistenceDao {
  int calls = 0;
  Completer<int> pending = Completer<int>();

  @override
  Future<int> cleanupReplay() {
    calls++;
    return pending.future;
  }
}
