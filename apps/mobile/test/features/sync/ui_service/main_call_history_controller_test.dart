import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_dependencies.dart';
import 'package:mirrorline/features/sync/service/main_observation_history_lifecycle_service.dart';
import 'package:mirrorline/features/sync/service/main_call_observation_history_service.dart';
import 'package:mirrorline/features/sync/ui_service/main_call_history_controller.dart';

class _Cursor implements CallObservationPageCursor {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reader implements MainCallObservationHistory {
  final requests = <Completer<CallObservationPage>>[];
  final limits = <int>[];
  final cursors = <CallObservationPageCursor?>[];
  @override
  Future<CallObservationPage> read({
    int limit = 50,
    CallObservationPageCursor? before,
  }) {
    limits.add(limit);
    cursors.add(before);
    final result = Completer<CallObservationPage>();
    requests.add(result);
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Service implements MainCallObservationHistoryService {
  final captures = <Completer<MainCallObservationHistory?>>[];
  @override
  Future<MainCallObservationHistory?> captureCurrent() {
    final result = Completer<MainCallObservationHistory?>();
    captures.add(result);
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CallObservationView _message(String number) => CallObservationView(
  senderDeviceId: 'source',
  callId: number,
  number: number,
  contactName: 'contact',
  observedAt: 1,
);

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('call provider does not access failing SMS service', () async {
    final service = _Service();
    final reader = _Reader();
    final changes = StreamController<void>.broadcast(sync: true);
    addTearDown(changes.close);
    final container = ProviderContainer(
      overrides: [
        mainCallObservationHistoryServiceProvider.overrideWithValue(service),
        mainSmsObservationHistoryServiceProvider.overrideWith(
          (ref) => throw StateError('SMS unavailable'),
        ),
        mainObservationHistoryInvalidationsProvider.overrideWithValue(
          changes.stream,
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      mainCallHistoryControllerProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    final controller = subscription.read();
    final opening = controller.open();
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      CallObservationPage([_message('one')], null),
    );
    await opening;
    expect(controller.items.single.number, 'one');
    expect(controller.unavailable, isFalse);
  });

  test('replaced provider discards previous delayed capture', () async {
    final service = _Service();
    final changes = StreamController<void>.broadcast(sync: true);
    addTearDown(changes.close);
    final container = ProviderContainer(
      overrides: [
        mainCallObservationHistoryServiceProvider.overrideWithValue(service),
        mainObservationHistoryInvalidationsProvider.overrideWithValue(
          changes.stream,
        ),
      ],
    );
    addTearDown(container.dispose);
    final oldSub = container.listen(
      mainCallHistoryControllerProvider,
      (_, _) {},
    );
    final old = oldSub.read();
    final pending = old.open();
    container.invalidate(mainCallHistoryControllerProvider);
    await container.pump();
    final replacement = oldSub.read();
    expect(identical(old, replacement), isFalse);
    final reader = _Reader();
    service.captures.first.complete(reader);
    await pending;
    expect(old.items, isEmpty);
    expect(replacement.items, isEmpty);
    expect(reader.requests, isEmpty);
    oldSub.close();
  });

  test('open and bounded pagination present immutable items', () async {
    final service = _Service();
    final reader = _Reader();
    final cursor = _Cursor();
    final controller = MainCallHistoryController(service: service);
    addTearDown(controller.dispose);
    final opening = controller.open();
    expect(controller.loading, isTrue);
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      CallObservationPage([_message('one')], cursor),
    );
    await opening;
    expect(controller.items.single.number, 'one');
    expect(controller.hasMore, isTrue);
    expect(() => controller.items.clear(), throwsUnsupportedError);
    final more = controller.loadMore();
    await controller.loadMore();
    expect(reader.requests.length, 2);
    expect(reader.limits, [50, 50]);
    expect(reader.cursors, [null, same(cursor)]);
    reader.requests.last.complete(CallObservationPage([_message('two')], null));
    await more;
    expect(controller.items.map((item) => item.number), ['one', 'two']);
    expect(controller.hasMore, isFalse);
  });

  test(
    'invalidation during next page clears prior items and ignores result',
    () async {
      final changes = StreamController<void>.broadcast(sync: true);
      addTearDown(changes.close);
      final service = _Service();
      final reader = _Reader();
      final controller = MainCallHistoryController(
        service: service,
        invalidations: changes.stream,
      );
      addTearDown(controller.dispose);
      final opening = controller.open();
      service.captures.single.complete(reader);
      await _flush();
      reader.requests.single.complete(
        CallObservationPage([_message('first')], _Cursor()),
      );
      await opening;
      final more = controller.loadMore();
      changes.add(null);
      reader.requests.last.complete(
        CallObservationPage([_message('late')], null),
      );
      await more;
      expect(controller.items, isEmpty);
      expect(controller.hasMore, isFalse);
      expect(controller.unavailable, isFalse);
    },
  );

  test('dispose clears loaded items and cursor without notification', () async {
    final service = _Service();
    final reader = _Reader();
    final controller = MainCallHistoryController(service: service);
    final opening = controller.open();
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      CallObservationPage([_message('private')], _Cursor()),
    );
    await opening;
    expect(controller.items, hasLength(1));
    expect(controller.hasMore, isTrue);
    var notified = false;
    controller.addListener(() => notified = true);
    controller.dispose();
    expect(controller.items, isEmpty);
    expect(controller.hasMore, isFalse);
    expect(notified, isFalse);
  });

  test('page error clears prior sensitive items', () async {
    final service = _Service();
    final reader = _Reader();
    final controller = MainCallHistoryController(service: service);
    addTearDown(controller.dispose);
    final opening = controller.open();
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      CallObservationPage([_message('first')], _Cursor()),
    );
    await opening;
    final more = controller.loadMore();
    reader.requests.last.completeError(StateError('lost role'));
    await more;
    expect(controller.items, isEmpty);
    expect(controller.hasMore, isFalse);
    expect(controller.unavailable, isTrue);
  });

  test('null or error fails closed and can retry', () async {
    final service = _Service();
    final controller = MainCallHistoryController(service: service);
    addTearDown(controller.dispose);
    var opening = controller.open();
    service.captures.last.complete(null);
    await opening;
    expect(controller.unavailable, isTrue);
    expect(controller.items, isEmpty);
    opening = controller.open();
    service.captures.last.completeError(StateError('unavailable'));
    await opening;
    expect(controller.unavailable, isTrue);
  });

  test(
    'invalidation discards delayed capture and page; dispose discards late result',
    () async {
      final changes = StreamController<void>.broadcast(sync: true);
      addTearDown(changes.close);
      final service = _Service();
      final reader = _Reader();
      final controller = MainCallHistoryController(
        service: service,
        invalidations: changes.stream,
      );
      var opening = controller.open();
      changes.add(null);
      service.captures.last.complete(reader);
      await opening;
      expect(reader.requests, isEmpty);
      expect(controller.items, isEmpty);
      opening = controller.open();
      service.captures.last.complete(reader);
      await _flush();
      changes.add(null);
      reader.requests.last.complete(
        CallObservationPage([_message('private')], null),
      );
      await opening;
      expect(controller.items, isEmpty);
      expect(controller.loading, isFalse);
      opening = controller.open();
      service.captures.last.complete(reader);
      await _flush();
      controller.dispose();
      reader.requests.last.complete(
        CallObservationPage([_message('late')], null),
      );
      await opening;
      expect(controller.items, isEmpty);
      expect(changes.hasListener, isFalse);
    },
  );
}
