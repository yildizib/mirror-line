import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sms/service/legacy_sms_action_service.dart';

final smsActionsProvider = Provider<SmsActions>(SmsActions.new);

class SmsActions {
  SmsActions(this._ref);
  final Ref _ref;
  bool get connected => _ref.read(legacySmsActionServiceProvider).connected;
  Future<bool> reply(
    String address,
    String body, {
    String? contactName,
    String? threadId,
  }) => _ref
      .read(legacySmsActionServiceProvider)
      .reply(address, body, contactName: contactName, threadId: threadId);
}
