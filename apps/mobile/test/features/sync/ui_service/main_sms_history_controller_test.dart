import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/service/main_sms_observation_history_service.dart';
import 'package:mirrorline/features/sync/ui_service/main_sms_history_controller.dart';

class _Cursor implements SmsObservationPageCursor {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reader implements MainSmsObservationHistory {
  final requests = <Completer<SmsObservationPage>>[];
  final limits = <int>[];
  final cursors = <SmsObservationPageCursor?>[];
  @override
  Future<SmsObservationPage> read({
    int limit = 50,
    SmsObservationPageCursor? before,
  }) {
    limits.add(limit);
    cursors.add(before);
    final result = Completer<SmsObservationPage>();
    requests.add(result);
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Service implements MainSmsObservationHistoryService {
  final captures = <Completer<MainSmsObservationHistory?>>[];
  @override
  Future<MainSmsObservationHistory?> captureCurrent() {
    final result = Completer<MainSmsObservationHistory?>();
    captures.add(result);
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SmsObservationView _message(String body) => SmsObservationView(
  senderDeviceId: 'source',
  id: body,
  address: 'address',
  body: body,
  threadId: 'thread',
  contactName: 'contact',
  observedAt: 1,
);

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('open and bounded pagination present immutable items', () async {
    final service = _Service();
    final reader = _Reader();
    final cursor = _Cursor();
    final controller = MainSmsHistoryController(service: service);
    addTearDown(controller.dispose);
    final opening = controller.open();
    expect(controller.loading, isTrue);
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      SmsObservationPage([_message('one')], cursor),
    );
    await opening;
    expect(controller.items.single.body, 'one');
    expect(controller.hasMore, isTrue);
    expect(() => controller.items.clear(), throwsUnsupportedError);
    final more = controller.loadMore();
    await controller.loadMore();
    expect(reader.requests.length, 2);
    expect(reader.limits, [50, 50]);
    expect(reader.cursors, [null, same(cursor)]);
    reader.requests.last.complete(SmsObservationPage([_message('two')], null));
    await more;
    expect(controller.items.map((item) => item.body), ['one', 'two']);
    expect(controller.hasMore, isFalse);
  });

  test(
    'invalidation during next page clears prior items and ignores result',
    () async {
      final changes = StreamController<void>.broadcast(sync: true);
      addTearDown(changes.close);
      final service = _Service();
      final reader = _Reader();
      final controller = MainSmsHistoryController(
        service: service,
        invalidations: changes.stream,
      );
      addTearDown(controller.dispose);
      final opening = controller.open();
      service.captures.single.complete(reader);
      await _flush();
      reader.requests.single.complete(
        SmsObservationPage([_message('first')], _Cursor()),
      );
      await opening;
      final more = controller.loadMore();
      changes.add(null);
      reader.requests.last.complete(
        SmsObservationPage([_message('late')], null),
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
    final controller = MainSmsHistoryController(service: service);
    final opening = controller.open();
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      SmsObservationPage([_message('private')], _Cursor()),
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
    final controller = MainSmsHistoryController(service: service);
    addTearDown(controller.dispose);
    final opening = controller.open();
    service.captures.single.complete(reader);
    await _flush();
    reader.requests.single.complete(
      SmsObservationPage([_message('first')], _Cursor()),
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
    final controller = MainSmsHistoryController(service: service);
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
      final controller = MainSmsHistoryController(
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
        SmsObservationPage([_message('private')], null),
      );
      await opening;
      expect(controller.items, isEmpty);
      expect(controller.loading, isFalse);
      opening = controller.open();
      service.captures.last.complete(reader);
      await _flush();
      controller.dispose();
      reader.requests.last.complete(
        SmsObservationPage([_message('late')], null),
      );
      await opening;
      expect(controller.items, isEmpty);
      expect(changes.hasListener, isFalse);
    },
  );
}
