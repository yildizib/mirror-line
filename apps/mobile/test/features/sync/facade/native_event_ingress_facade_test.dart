import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/service/native_event_ingress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.yildizib.mirrorline/telephony');
  const codec = StandardMethodCodec();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> emit(String type) async {
    final response = Completer<ByteData?>();
    messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(MethodCall(type, {'id': 1})),
      response.complete,
    );
    codec.decodeEnvelope((await response.future)!);
  }

  test(
    'routes product without legacy, network subscriber and safe replacement',
    () async {
      final first = NativeEventIngressFacade();
      final second = NativeEventIngressFacade();
      final events = <String>[];
      final service = NativeEventIngressService(first, (type, data) async {
        events.add(type);
      });
      final stale = service.start();
      final current = service.start();
      service.stop(stale);
      await emit('onSms');
      await emit('onCall');
      await emit('onNotification');
      await emit('onNotificationRemoved');
      expect(events, [
        'onSms',
        'onCall',
        'onNotification',
        'onNotificationRemoved',
      ]);
      var network = 0;
      final unsubscribe = first.subscribeNetwork((data) async {
        network++;
      });
      await emit('onNetworkChanged');
      unsubscribe();
      await emit('onNetworkChanged');
      expect(network, 1);
      second.start((type, data) async => events.add('second:$type'));
      service.stop(current);
      await emit('onSms');
      expect(events.last, 'second:onSms');
      second.stop();
      final restarted = service.start();
      await emit('onSms');
      expect(events.last, 'onSms');
      service.stop(restarted);
    },
  );

  test('async product error is returned to channel caller', () async {
    final facade = NativeEventIngressFacade();
    var calls = 0;
    facade.start((type, data) async {
      if (calls++ == 0) throw StateError('dispatch failed');
    });
    addTearDown(facade.stop);
    await expectLater(emit('onSms'), throwsA(isA<PlatformException>()));
    await emit('onSms');
    expect(calls, 2);
  });

  test(
    'network error reaches caller without skipping another subscriber',
    () async {
      final facade = NativeEventIngressFacade();
      facade.start((type, data) {});
      addTearDown(facade.stop);
      var delivered = 0;
      facade.subscribeNetwork((data) => throw StateError('network failed'));
      facade.subscribeNetwork((data) {
        delivered++;
      });
      await expectLater(
        emit('onNetworkChanged'),
        throwsA(isA<PlatformException>()),
      );
      expect(delivered, 1);
    },
  );

  test('stale channel owner cannot detach replacement', () async {
    final events = <String>[];
    final old = TelephonyChannel.setEventHandler(
      (type, data) => events.add('old'),
    );
    final replacement = TelephonyChannel.setEventHandler(
      (type, data) => events.add('new'),
    );
    TelephonyChannel.clearEventHandler(old);
    await emit('onSms');
    expect(events, ['new']);
    TelephonyChannel.clearEventHandler(replacement);
  });
}
