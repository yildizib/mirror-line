import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/facade/replay_retention_facade.dart';

final replayRetentionFacadeProvider =
    Provider.autoDispose<ReplayRetentionFacade>(
      (ref) => ReplayRetentionFacade(dao: SyncPersistenceDao()),
    );
