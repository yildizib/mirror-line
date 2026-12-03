import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/features/sync/facade/main_call_observation_history_facade.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:mirrorline/features/sync/ui_service/main_observation_history_controller.dart';

class _UnusedFacade implements MainCallObservationHistoryFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedCalls extends MainCallObservationHistoryService {
  _DelayedCalls() : super(_UnusedFacade());
  final pending = Completer<MainCallObservationHistory?>();
  @override
  Future<MainCallObservationHistory?> capture({
    required String userId,
    required String deviceId,
  }) => pending.future;
}

void main() {
  test('default provider composition fails closed without a session', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(mainCallObservationHistoryServiceProvider),
      isNotNull,
    );
    expect(container.read(mainSmsObservationHistoryServiceProvider), isNotNull);
    final subscription = container.listen(
      mainObservationHistoryControllerProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final controller = subscription.read();
    await controller.open(userId: 'user', deviceId: 'device');
    expect(controller.unavailable, isTrue);
    expect(controller.calls, isEmpty);
    expect(controller.messages, isEmpty);
  });

  test('missing services fail closed and leave both lists empty', () async {
    final controller = MainObservationHistoryController(calls: null, sms: null);
    addTearDown(controller.dispose);
    await controller.open(userId: 'user', deviceId: 'device');
    expect(controller.unavailable, isTrue);
    expect(controller.calls, isEmpty);
    expect(controller.messages, isEmpty);
  });

  test(
    'invalidation listener rejects late capture and stops on dispose',
    () async {
      final changes = StreamController<void>.broadcast(sync: true);
      addTearDown(changes.close);
      final service = _DelayedCalls();
      final controller = MainObservationHistoryController(
        calls: service,
        sms: null,
        invalidations: changes.stream,
      );
      final pending = controller.open(userId: 'old', deviceId: 'device');
      changes.add(null);
      service.pending.complete(null);
      await pending;
      expect(controller.loading, isFalse);
      expect(controller.unavailable, isFalse);
      controller.dispose();
      expect(changes.hasListener, isFalse);
    },
  );

  test('account transition discards late capture result', () async {
    final service = _DelayedCalls();
    final controller = MainObservationHistoryController(
      calls: service,
      sms: null,
    );
    addTearDown(controller.dispose);
    final pending = controller.open(userId: 'old', deviceId: 'device');
    controller.clear();
    service.pending.complete(null);
    await pending;
    expect(controller.loading, isFalse);
    expect(controller.unavailable, isFalse);
    expect(controller.calls, isEmpty);
    expect(controller.messages, isEmpty);
  });
}
