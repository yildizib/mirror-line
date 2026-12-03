import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.yildizib.mirrorline/telephony');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final commands = <String, Future<void> Function()>{
    'startListening': TelephonyChannel.startListening,
    'stopListening': TelephonyChannel.stopListening,
    'startService': TelephonyChannel.startService,
    'stopService': TelephonyChannel.stopService,
    'sendSms': () => TelephonyChannel.sendSms('+15551234567', 'hello'),
  };
  final settings = <String, Future<void> Function()>{
    'openNotificationListenerSettings':
        TelephonyChannel.openNotificationListenerSettings,
    'openAutoStartSettings': TelephonyChannel.openAutoStartSettings,
    'openBatterySaverSettings': TelephonyChannel.openBatterySaverSettings,
  };
  final checks = <String, Future<bool> Function()>{
    'isNotificationListenerEnabled':
        TelephonyChannel.isNotificationListenerEnabled,
    'hasKnownAutoStartSettings': TelephonyChannel.hasKnownAutoStartSettings,
    'hasKnownBatterySaverSettings':
        TelephonyChannel.hasKnownBatterySaverSettings,
  };
  final lookups = <String, Future<String?> Function()>{
    'resolveContactName': () =>
        TelephonyChannel.resolveContactName('+15551234567'),
    'getLocalIp': TelephonyChannel.getLocalIp,
  };

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  test(
    'foreground SMS ingress uses exact epoch and propagates failure',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'startForegroundSmsIngress') return true;
        return null;
      });
      expect(await TelephonyChannel.startForegroundSmsIngress('epoch'), isTrue);
      await TelephonyChannel.stopForegroundSmsIngress('epoch');
      expect(calls.map((call) => call.method), [
        'startForegroundSmsIngress',
        'stopForegroundSmsIngress',
      ]);
      expect(calls.map((call) => call.arguments), [
        {'epoch': 'epoch'},
        {'epoch': 'epoch'},
      ]);
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'unavailable');
      });
      await expectLater(
        TelephonyChannel.startForegroundSmsIngress('epoch'),
        throwsA(isA<PlatformException>()),
      );
    },
  );

  test('commands send the native contract and exact SMS arguments', () async {
    final received = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      received.add(call);
      return null;
    });
    for (final command in {...commands, ...settings}.entries) {
      await command.value();
      expect(received.last.method, command.key);
      expect(
        received.last.arguments,
        command.key == 'sendSms'
            ? {'address': '+15551234567', 'body': 'hello'}
            : null,
      );
    }
    expect(received, hasLength(commands.length + settings.length));
  });

  test(
    'native rejection result preserves true false and null fallback',
    () async {
      for (final result in [true, false, null]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'rejectCall');
          expect(call.arguments, isNull);
          return result;
        });
        expect(await TelephonyChannel.rejectCall(), result ?? false);
      }
    },
  );

  test('capability checks preserve native results and default false', () async {
    for (final check in checks.entries) {
      for (final value in [true, false, null]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, check.key);
          expect(call.arguments, isNull);
          return value;
        });
        expect(await check.value(), value ?? false, reason: check.key);
      }
    }
  });

  test('contact and network queries preserve nullable native values', () async {
    for (final lookup in lookups.entries) {
      for (final value in ['native-value', null]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, lookup.key);
          expect(
            call.arguments,
            lookup.key == 'resolveContactName'
                ? {'number': '+15551234567'}
                : null,
          );
          return value;
        });
        expect(await lookup.value(), value);
      }
    }
  });

  test('unsupported platforms use documented safe fallbacks', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw MissingPluginException();
    });
    for (final command in {...commands, ...settings}.values) {
      await command();
    }
    expect(await TelephonyChannel.rejectCall(), isFalse);
    for (final check in checks.values) {
      expect(await check(), isFalse);
    }
    for (final lookup in lookups.values) {
      expect(await lookup(), isNull);
    }
  });

  test(
    'action failures propagate while optional settings degrade safely',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'DENIED', message: 'Permission denied');
      });
      for (final command in commands.values) {
        await expectLater(
          command(),
          throwsA(
            isA<Exception>().having(
              (error) => error.toString(),
              'message',
              contains('Permission denied'),
            ),
          ),
        );
      }
      await expectLater(TelephonyChannel.rejectCall(), throwsException);
      for (final command in settings.values) {
        await command();
      }
      for (final check in checks.values) {
        expect(await check(), isFalse);
      }
      for (final lookup in lookups.values) {
        expect(await lookup(), isNull);
      }
    },
  );

  test(
    'native events dispatch only supported methods with decoded data',
    () async {
      final received = <(String, Map<dynamic, dynamic>)>[];
      TelephonyChannel.setEventHandler((type, data) {
        received.add((type, data));
      });
      const codec = StandardMethodCodec();
      Future<void> emit(String method, Object? data) async {
        final reply = Completer<ByteData?>();
        messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(MethodCall(method, data)),
          reply.complete,
        );
        expect(codec.decodeEnvelope((await reply.future)!), isNull);
      }

      for (final type in [
        'onCall',
        'onSms',
        'onNotification',
        'onNotificationRemoved',
        'onNetworkChanged',
      ]) {
        await emit(type, {'id': 7, 'active': true});
        expect(received.last.$1, type);
        expect(received.last.$2, {'id': 7, 'active': true});
      }
      await emit('onSms', null);
      expect(received.last.$1, 'onSms');
      expect(received.last.$2, isEmpty);
      await emit('unsupportedEvent', {'id': 9});
      expect(received, hasLength(6));
    },
  );
}
