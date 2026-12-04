import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/sms/base/sms_message_dao.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/shared/presentation/message_presentation_extensions.dart';
import 'package:mirrorline/features/sync/base/legacy_lan/message_protocol.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/features/sync/base/transport_ports.dart';
import 'package:uuid/uuid.dart';

final smsFacadeProvider = StateNotifierProvider<SmsFacade, List<SmsMessage>>((
  ref,
) {
  final connectionFacade = ref.read(syncFacadeProvider.notifier);
  return SmsFacade(
    ref: ref,
    logger: Logger(),
    isSource: () => connectionFacade.isSource,
    sendOrQueue: connectionFacade.sendOrQueue,
    guardedSendOrQueue: (type, payload, current) =>
        connectionFacade.sendOrQueue(type, payload, current: current),
    notify: connectionFacade.notify,
  );
});

/// Merges the old SmsListNotifier (state + DAO ops) and SmsEventHandler
/// (native/peer message handling) into one Facade, per issue #39's F1 --
/// same reasoning as CallFacade. Pure delegation, no behavior change.
class SmsFacade extends StateNotifier<List<SmsMessage>> {
  final SmsMessageDao _dao = SmsMessageDao();
  final Ref _ref;
  final Logger _logger;
  final bool Function() _isSource;
  final SendOrQueue _sendOrQueue;
  final GuardedSendOrQueue? _guardedSendOrQueue;
  final ShowNotification _notify;

  SmsFacade({
    required this._ref,
    required this._logger,
    required this._isSource,
    required this._sendOrQueue,
    GuardedSendOrQueue? guardedSendOrQueue,
    required this._notify,
    // ignore: prefer_initializing_formals
  }) : _guardedSendOrQueue = guardedSendOrQueue,
       super([]) {
    load();
  }

  // -----------------------------------------------------------------------
  // State (formerly SmsListNotifier)
  // -----------------------------------------------------------------------

  int _loadGeneration = 0;

  Future<void> load() async {
    final generation = ++_loadGeneration;
    final messages = await _dao.getAll();
    if (mounted && generation == _loadGeneration) state = messages;
  }

  Future<List<SmsMessage>> loadRecent({
    required int limit,
    DateTime? since,
  }) async {
    return _dao.getRecent(limit: limit, since: since);
  }

  Future<List<SmsMessage>> loadOlder({
    required int limit,
    required int offset,
    DateTime? before,
  }) async {
    return _dao.getOlder(limit: limit, offset: offset, before: before);
  }

  Future<List<SmsMessage>> loadRecentByThread({
    required String threadId,
    required int limit,
  }) async {
    return _dao.getRecentByThread(threadId: threadId, limit: limit);
  }

  Future<List<SmsMessage>> loadOlderByThread({
    required String threadId,
    required int limit,
    required int offset,
  }) async {
    return _dao.getOlderByThread(
      threadId: threadId,
      limit: limit,
      offset: offset,
    );
  }

  Future<List<SmsMessage>> loadRecentByAddress({
    required String address,
    required int limit,
  }) async {
    return _dao.getRecentByAddress(address: address, limit: limit);
  }

  Future<List<SmsMessage>> loadOlderByAddress({
    required String address,
    required int limit,
    required int offset,
  }) async {
    return _dao.getOlderByAddress(
      address: address,
      limit: limit,
      offset: offset,
    );
  }

  /// Upsert: replaces the existing entry if [message.id] is already
  /// present instead of appending a duplicate (see CallFacade.add for why
  /// this matters -- native events can repeat for what is logically the
  /// same message).
  Future<void> add(SmsMessage message) async {
    await _dao.insert(message);
    final exists = state.any((m) => m.id == message.id);
    state = exists
        ? state.map((m) => m.id == message.id ? message : m).toList()
        : [message, ...state];
  }

  Future<void> updateStatus(String id, String status) async {
    await _dao.updateStatus(id, status);
    state = state
        .map((m) => m.id == id ? m.copyWith(status: status) : m)
        .toList();
  }

  /// Marks any outgoing SMS still stuck on 'pending' as 'failed' once
  /// older than [threshold] -- its sms_status ack was lost mid-flight, or
  /// the peer never reconnected long enough for the queued ack to retry.
  /// Independent of the offline queue's own retry count, which only
  /// advances when the connection actually comes back up: without this,
  /// a message could otherwise show "Gönderiliyor" forever.
  Future<void> failStalePending(Duration threshold) async {
    final cutoff = DateTime.now().subtract(threshold);
    final stale = state.where(
      (m) =>
          m.status == 'pending' &&
          m.direction == 'outgoing' &&
          m.timestamp.isBefore(cutoff),
    );
    for (final m in stale) {
      await updateStatus(m.id, 'failed');
    }
  }

  Future<void> remove(String id) async {
    await _dao.delete(id);
    state = state.where((m) => m.id != id).toList();
  }

  /// Permanently deletes every message in [ids] (used by multi-select clear).
  Future<void> removeMany(Iterable<String> ids) async {
    final idSet = ids.toSet();
    for (final id in idSet) {
      await _dao.delete(id);
    }
    state = state.where((m) => !idSet.contains(m.id)).toList();
  }

  /// Deletes every message exchanged with [address] -- i.e. an entire
  /// thread, used from the SMS list's per-thread swipe-to-delete.
  Future<void> removeThread(String address) async {
    final toRemove = state
        .where((m) => m.address == address)
        .map((m) => m.id)
        .toSet();
    if (toRemove.isEmpty) return;
    for (final id in toRemove) {
      await _dao.delete(id);
    }
    state = state.where((m) => !toRemove.contains(m.id)).toList();
  }

  /// Permanently deletes all messages (used by "clear all" / device reset).
  Future<void> removeAll() async {
    await _dao.deleteAll();
    state = [];
  }

  // -----------------------------------------------------------------------
  // Native events (Source device only) -- formerly SmsEventHandler
  // -----------------------------------------------------------------------

  Future<void> handleNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    bool Function()? beforeSend,
  }) async {
    final message = await recordNativeEvent(data, id: id, now: now);
    if (beforeSend != null && !beforeSend()) return;
    final payload = <String, dynamic>{
      'id': message.id,
      'address': message.address,
      'contact_name': message.contactName,
      'body': message.body,
      'thread_id': message.threadId,
      'timestamp': message.timestamp.millisecondsSinceEpoch,
    };
    final guarded = _guardedSendOrQueue;
    if (beforeSend != null) {
      if (guarded == null) return;
      await guarded(MessageTypes.smsIncoming, payload, beforeSend);
    } else {
      await _sendOrQueue(MessageTypes.smsIncoming, payload);
    }
  }

  /// Records a native incoming SMS without choosing a transport.
  Future<SmsMessage> recordNativeEvent(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
  }) async {
    final address = (data['address'] as String?) ?? '';
    final contactName = (data['contactName'] as String?) ?? '';
    final body = (data['body'] as String?) ?? '';
    final threadId = (data['threadId'] as String?) ?? '';
    final message = SmsMessage(
      id: id,
      threadId: threadId,
      address: address,
      contactName: contactName,
      body: body,
      encrypted: '',
      direction: 'incoming',
      status: 'received',
      timestamp: now,
      createdAt: now,
    );
    await add(message);
    return message;
  }

  // -----------------------------------------------------------------------
  // Incoming peer messages (either device)
  // -----------------------------------------------------------------------

  Future<void> handleVerifiedEvent(
    String type,
    Map<String, dynamic> payload,
    String messageId,
    String encryptedPayload,
    DateTime receivedAt,
  ) => handleIncomingMessage(
    type,
    payload,
    MirrorMessage(
      type: type,
      id: messageId,
      payload: encryptedPayload,
      timestamp: receivedAt.millisecondsSinceEpoch,
    ),
    receivedAt,
  );

  Future<void> handleIncomingMessage(
    String type,
    Map<String, dynamic> payload,
    MirrorMessage message,
    DateTime now,
  ) async {
    switch (type) {
      case MessageTypes.smsIncoming:
        final address = payload['address'] as String? ?? '';
        var contactName = payload['contact_name'] as String? ?? '';
        if (contactName.isEmpty) {
          contactName =
              await TelephonyChannel.resolveContactName(address) ?? '';
        }
        final body = payload['body'] as String? ?? '';
        final id = payload['id'] as String? ?? message.id;
        final smsEvent = SmsMessage(
          id: id,
          threadId: payload['thread_id'] as String? ?? '',
          address: address,
          contactName: contactName,
          body: body,
          encrypted: message.payload,
          direction: 'incoming',
          status: 'received',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            payload['timestamp'] as int? ?? now.millisecondsSinceEpoch,
          ),
          createdAt: now,
        );
        await add(smsEvent);
        await _notify(
          id: int.tryParse(id) ?? 2,
          title: smsEvent.displayName(appL10n(_ref)),
          body: body,
          payload: NotificationPayload(type: 'sms', id: id, address: address),
        );
        break;

      case MessageTypes.smsOutgoing:
        if (_isSource()) {
          final address = payload['address'] as String? ?? '';
          final body = payload['body'] as String? ?? '';
          final id = payload['id'] as String? ?? message.id;
          var status = 'sent';
          try {
            await TelephonyChannel.sendSms(address, body);
          } catch (e) {
            _logger.e('SMS send failed: $e');
            status = 'failed';
          }
          await add(
            SmsMessage(
              id: id,
              threadId: payload['thread_id'] as String? ?? '',
              address: address,
              contactName: payload['contact_name'] as String? ?? '',
              body: body,
              encrypted: message.payload,
              direction: 'outgoing',
              status: status,
              timestamp: DateTime.fromMillisecondsSinceEpoch(
                payload['timestamp'] as int? ?? now.millisecondsSinceEpoch,
              ),
              createdAt: now,
            ),
          );
          // Queued (not fire-and-forget): if the connection drops between
          // sending the SMS and acking it, a direct socket write would be
          // silently lost, leaving the Main device's copy stuck on
          // 'pending' ("Gönderiliyor") forever with nothing left to ever
          // correct it. Queuing lets this retry once the connection is
          // back, same as every other outgoing message type.
          await _sendOrQueue(MessageTypes.smsStatus, {
            'id': id,
            'status': status,
          });
        }
        break;

      case MessageTypes.smsStatus:
        final id = payload['id'] as String?;
        final status = payload['status'] as String? ?? 'sent';
        if (id != null) {
          await updateStatus(id, status);
        }
        break;

      default:
        _logger.i('SmsFacade: unhandled message type $type');
    }
  }

  // -----------------------------------------------------------------------
  // Outgoing (with offline queue, via the injected sendOrQueue)
  // -----------------------------------------------------------------------

  Future<bool> sendSmsNotification(String address, String body, {String? id}) {
    final smsId = id ?? const Uuid().v4();
    return _sendOrQueue(MessageTypes.smsIncoming, {
      'id': smsId,
      'address': address,
      'body': body,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<bool> sendReplySms(
    String address,
    String body, {
    String? id,
    String? contactName,
    String? threadId,
  }) async {
    final smsId = id ?? const Uuid().v4();
    final now = DateTime.now();
    await add(
      SmsMessage(
        id: smsId,
        threadId: threadId ?? '',
        address: address,
        contactName: contactName ?? '',
        body: body,
        encrypted: '',
        direction: 'outgoing',
        status: 'pending',
        timestamp: now,
        createdAt: now,
      ),
    );
    return _sendOrQueue(MessageTypes.smsOutgoing, {
      'id': smsId,
      'address': address,
      'body': body,
      if (contactName != null && contactName.isNotEmpty)
        'contact_name': contactName,
      if (threadId != null && threadId.isNotEmpty) 'thread_id': threadId,
      'timestamp': now.millisecondsSinceEpoch,
    });
  }
}
