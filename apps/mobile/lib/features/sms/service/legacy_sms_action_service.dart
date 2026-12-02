import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';

final legacySmsActionServiceProvider = Provider<LegacySmsActionService>(
  LegacySmsActionService.new,
);

/// User-initiated legacy reply; connection and queue semantics are unchanged.
class LegacySmsActionService {
  LegacySmsActionService(this._ref);
  final Ref _ref;
  bool get connected => _ref.read(syncFacadeProvider);

  Future<bool> reply(
    String address,
    String body, {
    String? contactName,
    String? threadId,
  }) => _ref
      .read(syncFacadeProvider.notifier)
      .sendReplySms(
        address,
        body,
        contactName: contactName,
        threadId: threadId,
      );
}
