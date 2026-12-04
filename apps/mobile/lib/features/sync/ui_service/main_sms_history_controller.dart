// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_lifecycle_service.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';

final mainSmsHistoryControllerProvider =
    ChangeNotifierProvider.autoDispose<MainSmsHistoryController>((ref) {
      return MainSmsHistoryController(
        service: ref.watch(mainSmsObservationHistoryServiceProvider),
        invalidations: ref.watch(mainSmsHistoryInvalidationsProvider),
      );
    });

/// Equality-only identity within one captured history session.
final class SmsSourceKey {
  const SmsSourceKey._(this._scope, this._device);
  final Object _scope;
  final String _device;
  @override
  bool operator ==(Object other) =>
      other is SmsSourceKey &&
      identical(_scope, other._scope) &&
      _device == other._device;
  @override
  int get hashCode => Object.hash(_scope, _device);
  @override
  String toString() => 'SmsSourceKey';
}

/// Equality-only thread identity; never a display label.
final class SmsThreadKey {
  const SmsThreadKey._(this._source, this._kind, this._value);
  final SmsSourceKey _source;
  final int _kind;
  final Object _value;
  @override
  bool operator ==(Object other) =>
      other is SmsThreadKey &&
      _source == other._source &&
      _kind == other._kind &&
      _value == other._value;
  @override
  int get hashCode => Object.hash(_source, _kind, _value);
  @override
  String toString() => 'SmsThreadKey';
}

class PresentedMainSms {
  const PresentedMainSms({
    required this.address,
    required this.contactName,
    required this.body,
    required this.observedAt,
    required this.sourceKey,
    required this.sourceOrdinal,
    required this.threadKey,
    this.sourceLabel,
  });
  final String address, contactName, body;
  final int observedAt;
  final SmsSourceKey sourceKey;
  final int sourceOrdinal;
  final SmsThreadKey threadKey;
  final String? sourceLabel;
}

/// Read-only local SMS history, independent of call history and relay polling.
class MainSmsHistoryController extends ChangeNotifier {
  MainSmsHistoryController({
    required MainSmsObservationHistoryService? service,
    Stream<void>? invalidations,
  }) : _service = service {
    _subscription = invalidations?.listen((_) {
      invalidated = true;
      clear();
    });
  }

  final MainSmsObservationHistoryService? _service;
  StreamSubscription<void>? _subscription;
  MainSmsObservationHistory? _reader;
  SmsObservationPageCursor? _next;
  List<PresentedMainSms> _items = const [];
  List<PresentedMainSms> get items => _items;
  bool loading = false;
  bool unavailable = false;
  bool invalidated = false;
  bool get hasMore => _next != null;
  int _generation = 0;
  bool _disposed = false;
  Object _scope = Object();
  final _sourceOrdinals = <SmsSourceKey, int>{};

  void clear() {
    _generation++;
    _scope = Object();
    _sourceOrdinals.clear();
    _reader = null;
    _next = null;
    _items = const [];
    loading = false;
    unavailable = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> open() async {
    if (_disposed) return;
    clear();
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final reader = await _service?.captureCurrent();
      if (_disposed || generation != _generation) return;
      if (reader == null) throw StateError('SMS history unavailable');
      final page = await reader.read(limit: 50);
      if (_disposed || generation != _generation) return;
      _reader = reader;
      _setPage(page, append: false);
      loading = false;
      notifyListeners();
    } catch (_) {
      _fail(generation);
    }
  }

  Future<void> loadMore() async {
    final reader = _reader;
    final next = _next;
    if (_disposed || loading || reader == null || next == null) return;
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final page = await reader.read(limit: 50, before: next);
      if (_disposed || generation != _generation) return;
      _setPage(page, append: true);
      loading = false;
      notifyListeners();
    } catch (_) {
      _fail(generation);
    }
  }

  void _setPage(SmsObservationPage page, {required bool append}) {
    _items = List.unmodifiable([
      if (append) ..._items,
      ...page.items.map((item) {
        if (item.senderDeviceId.trim().isEmpty) {
          throw StateError('SMS source unavailable');
        }
        final source = SmsSourceKey._(_scope, item.senderDeviceId);
        final kind = item.address.trim().isEmpty
            ? 2
            : item.threadId.trim().isNotEmpty
            ? 0
            : 1;
        if (kind == 2 && item.id.trim().isEmpty) {
          throw StateError('SMS identity unavailable');
        }
        final Object value = kind == 0
            ? item.threadId
            : kind == 1
            ? item.address
            : Object();
        return PresentedMainSms(
          address: item.address,
          contactName: item.contactName,
          body: item.body,
          observedAt: item.observedAt,
          sourceKey: source,
          sourceOrdinal: _sourceOrdinals.putIfAbsent(
            source,
            () => _sourceOrdinals.length + 1,
          ),
          threadKey: SmsThreadKey._(source, kind, value),
          sourceLabel: item.sourceLabel,
        );
      }),
    ]);
    _next = page.next;
  }

  void _fail(int generation) {
    if (_disposed || generation != _generation) return;
    clear();
    unavailable = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _reader = null;
    _next = null;
    _items = const [];
    _sourceOrdinals.clear();
    loading = false;
    unavailable = false;
    _subscription?.cancel();
    super.dispose();
  }
}
