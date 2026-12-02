import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/calls/service/legacy_call_action_service.dart';

final callActionsProvider = Provider<CallActions>(CallActions.new);

class CallActions {
  CallActions(this._ref);
  final Ref _ref;
  void reject(String id) =>
      _ref.read(legacyCallActionServiceProvider).reject(id);
  Future<void> removeMany(Iterable<String> ids) =>
      _ref.read(legacyCallActionServiceProvider).removeMany(ids);
}
