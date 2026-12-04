import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';
import 'package:mirrorline/features/sms/domain/sms_message.dart';
import 'package:mirrorline/features/sms/facade/sms_facade.dart';

/// A history record exposes only fields needed by the legacy SMS screens.
class SmsHistoryRecord {
  SmsHistoryRecord(SmsMessage message)
    : id = message.id,
      threadId = message.threadId,
      address = message.address,
      contactName = message.contactName,
      body = message.body,
      direction = message.direction,
      status = message.status,
      timestamp = message.timestamp;

  final String id;
  final String threadId;
  final String address;
  final String contactName;
  final String body;
  final String direction;
  final String status;
  final DateTime timestamp;
}

final smsHistoryServiceProvider = Provider<SmsHistoryService>(
  SmsHistoryService.new,
);

/// Emits on every facade state change, including updates with the same count.
final smsHistoryRecordsProvider = Provider<List<SmsHistoryRecord>>(
  (ref) => ref.watch(smsFacadeProvider).map(SmsHistoryRecord.new).toList(),
);

/// Recreates consumers after a committed history reset.
final smsHistoryResetProvider = Provider<int>(
  (ref) => ref.watch(historyChangeSignalProvider),
);

class SmsHistoryService {
  SmsHistoryService(this._ref);
  final Ref _ref;

  Future<List<SmsHistoryRecord>> _records(
    Future<List<SmsMessage>> result,
  ) async => (await result).map(SmsHistoryRecord.new).toList();

  Future<List<SmsHistoryRecord>> recent({
    required int limit,
    DateTime? since,
  }) => _records(
    _ref
        .read(smsFacadeProvider.notifier)
        .loadRecent(limit: limit, since: since),
  );

  Future<List<SmsHistoryRecord>> older({
    required int limit,
    required int offset,
    DateTime? before,
  }) => _records(
    _ref
        .read(smsFacadeProvider.notifier)
        .loadOlder(limit: limit, offset: offset, before: before),
  );

  Future<List<SmsHistoryRecord>> recentByAddress({
    required String address,
    required int limit,
  }) => _records(
    _ref
        .read(smsFacadeProvider.notifier)
        .loadRecentByAddress(address: address, limit: limit),
  );

  Future<List<SmsHistoryRecord>> olderByAddress({
    required String address,
    required int limit,
    required int offset,
  }) => _records(
    _ref
        .read(smsFacadeProvider.notifier)
        .loadOlderByAddress(address: address, limit: limit, offset: offset),
  );

  Future<void> removeThread(String address) =>
      _ref.read(smsFacadeProvider.notifier).removeThread(address);
}
