import 'dart:convert';

import 'package:mirrorline/features/sync/base/outbox/queue_service.dart';
import 'package:mirrorline/features/sync/base/transport_ports.dart';

/// Existing direct-connection send and offline queue admission boundary.
/// Queue draining and transport lifecycle remain with the owning SyncFacade.
class LegacyOutboundFacade {
  const LegacyOutboundFacade({
    required SendOrQueue send,
    required QueueService queue,
    void Function(String type)? onQueued,
  }) : this._(send, queue, onQueued);

  const LegacyOutboundFacade._(this._send, this._queue, this._onQueued);

  final SendOrQueue _send;
  final QueueService _queue;
  final void Function(String type)? _onQueued;

  Future<bool> sendOrQueue(
    String type,
    Map<String, dynamic> payload, {
    bool Function()? current,
  }) async {
    if (current != null && !current()) return false;
    final sent = await _send(type, payload);
    if (!sent) {
      if (current != null && !current()) return false;
      await _queue.enqueue(type, jsonEncode(payload));
      _onQueued?.call(type);
    }
    return sent;
  }
}
