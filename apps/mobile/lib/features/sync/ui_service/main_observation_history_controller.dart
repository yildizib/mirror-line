// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_lifecycle_service.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';

final mainObservationHistoryControllerProvider =
    ChangeNotifierProvider.autoDispose<MainObservationHistoryController>((ref) {
      final controller = MainObservationHistoryController(
        calls: ref.watch(mainCallObservationHistoryServiceProvider),
        sms: ref.watch(mainSmsObservationHistoryServiceProvider),
        invalidations: ref.watch(mainObservationHistoryInvalidationsProvider),
      );
      return controller;
    });

class PresentedCallObservation {
  const PresentedCallObservation(
    this.number,
    this.contactName,
    this.observedAt,
  );
  final String number, contactName;
  final int observedAt;
}

class PresentedSmsObservation {
  const PresentedSmsObservation(
    this.address,
    this.body,
    this.contactName,
    this.observedAt,
  );
  final String address, body, contactName;
  final int observedAt;
}

/// Independent read-only lists; no legacy actions or network polling.
class MainObservationHistoryController extends ChangeNotifier {
  MainObservationHistoryController({
    required MainCallObservationHistoryService? calls,
    required MainSmsObservationHistoryService? sms,
    Stream<void>? invalidations,
  }) : _calls = calls,
       _sms = sms {
    _subscription = invalidations?.listen((_) => clear());
  }
  StreamSubscription<void>? _subscription;
  final MainCallObservationHistoryService? _calls;
  final MainSmsObservationHistoryService? _sms;
  MainCallObservationHistory? _callReader;
  MainSmsObservationHistory? _smsReader;
  CallObservationPageCursor? _callNext;
  SmsObservationPageCursor? _smsNext;
  List<PresentedCallObservation> _callItems = const [];
  List<PresentedCallObservation> get calls => _callItems;
  List<PresentedSmsObservation> _messages = const [];
  List<PresentedSmsObservation> get messages => _messages;
  bool loading = false, unavailable = false;
  bool get moreCalls => _callNext != null;
  bool get moreMessages => _smsNext != null;
  int _generation = 0;
  bool _disposed = false;

  /// Clears sensitive state and invalidates any pending page.
  void clear() {
    _generation++;
    _callReader = null;
    _smsReader = null;
    _callNext = null;
    _smsNext = null;
    _callItems = const [];
    _messages = const [];
    loading = false;
    unavailable = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> open({required String userId, required String deviceId}) async {
    clear();
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final callReader = await _calls?.capture(
        userId: userId,
        deviceId: deviceId,
      );
      final smsReader = await _sms?.capture(userId: userId, deviceId: deviceId);
      if (_disposed || generation != _generation) return;
      if (callReader == null || smsReader == null) {
        throw StateError('Unavailable');
      }
      final callPage = await callReader.read();
      final smsPage = await smsReader.read();
      if (_disposed || generation != _generation) return;
      _callReader = callReader;
      _smsReader = smsReader;
      _setCalls(callPage, append: false);
      _setSms(smsPage, append: false);
      loading = false;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      clear();
      unavailable = true;
      notifyListeners();
    }
  }

  Future<void> loadMoreCalls() async {
    final reader = _callReader;
    final next = _callNext;
    if (loading || reader == null || next == null) return;
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final page = await reader.read(before: next);
      if (_disposed || generation != _generation) return;
      _setCalls(page, append: true);
      loading = false;
      notifyListeners();
    } catch (_) {
      _fail(generation);
    }
  }

  Future<void> loadMoreMessages() async {
    final reader = _smsReader;
    final next = _smsNext;
    if (loading || reader == null || next == null) return;
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final page = await reader.read(before: next);
      if (_disposed || generation != _generation) return;
      _setSms(page, append: true);
      loading = false;
      notifyListeners();
    } catch (_) {
      _fail(generation);
    }
  }

  void _fail(int generation) {
    if (_disposed || generation != _generation) return;
    clear();
    unavailable = true;
    notifyListeners();
  }

  void _setCalls(CallObservationPage page, {required bool append}) {
    _callItems = List.unmodifiable([
      if (append) ...calls,
      ...page.items.map(
        (e) => PresentedCallObservation(e.number, e.contactName, e.observedAt),
      ),
    ]);
    _callNext = page.next;
  }

  void _setSms(SmsObservationPage page, {required bool append}) {
    _messages = List.unmodifiable([
      if (append) ...messages,
      ...page.items.map(
        (e) => PresentedSmsObservation(
          e.address,
          e.body,
          e.contactName,
          e.observedAt,
        ),
      ),
    ]);
    _smsNext = page.next;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _subscription?.cancel();
    super.dispose();
  }
}
