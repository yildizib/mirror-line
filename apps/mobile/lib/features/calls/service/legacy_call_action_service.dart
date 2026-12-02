import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';

final legacyCallActionServiceProvider = Provider<LegacyCallActionService>(
  LegacyCallActionService.new,
);

/// Retains the existing local update and legacy reject dispatch semantics.
class LegacyCallActionService {
  LegacyCallActionService(this._ref);
  final Ref _ref;

  void reject(String id) {
    unawaited(
      _ref.read(callFacadeProvider.notifier).updateStatus(id, 'rejected'),
    );
    unawaited(_ref.read(syncFacadeProvider.notifier).sendCallRejected(id));
  }

  Future<void> removeMany(Iterable<String> ids) =>
      _ref.read(callFacadeProvider.notifier).removeMany(ids);
}
