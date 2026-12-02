import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sms/ui_service/sms_actions_controller.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync(super.state);
  (String, String, String?, String?)? reply;
  @override
  Future<bool> sendReplySms(
    String address,
    String body, {
    String? id,
    String? contactName,
    String? threadId,
  }) async {
    reply = (address, body, contactName, threadId);
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('SMS action preserves connectivity, reply fields and result', () async {
    final sync = _Sync(true);
    final container = ProviderContainer(
      overrides: [syncFacadeProvider.overrideWith((ref) => sync)],
    );
    addTearDown(container.dispose);
    final actions = container.read(smsActionsProvider);
    expect(actions.connected, isTrue);
    expect(
      await actions.reply(
        'address',
        'body',
        contactName: 'name',
        threadId: 'thread',
      ),
      isFalse,
    );
    expect(sync.reply, ('address', 'body', 'name', 'thread'));
  });
}
