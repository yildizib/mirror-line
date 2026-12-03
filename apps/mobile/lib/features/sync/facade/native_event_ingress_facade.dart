import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/telephony/telephony_channel.dart';

final nativeEventIngressFacadeProvider = Provider<NativeEventIngressFacade>(
  (ref) => NativeEventIngressFacade(),
);

typedef NativeEventHandler =
    FutureOr<void> Function(String type, Map<dynamic, dynamic> data);
typedef NativeNetworkHandler =
    FutureOr<void> Function(Map<dynamic, dynamic> data);

/// One channel owner and independently removable network subscribers.
class NativeEventIngressFacade {
  Future<bool> startForegroundSms(String epoch) =>
      TelephonyChannel.startForegroundSmsIngress(epoch);
  Future<void> stopForegroundSms(String epoch) =>
      TelephonyChannel.stopForegroundSmsIngress(epoch);

  Object? _owner;
  final _networkHandlers = <Object, NativeNetworkHandler>{};

  void start(NativeEventHandler product) {
    if (_owner != null) return;
    _owner = TelephonyChannel.setEventHandler((type, data) async {
      if (type == 'onNetworkChanged') {
        await Future.wait([
          for (final handler in List<NativeNetworkHandler>.of(
            _networkHandlers.values,
          ))
            Future<void>.sync(() => handler(data)),
        ]);
      } else {
        await product(type, data);
      }
    });
  }

  void stop() {
    final owner = _owner;
    _owner = null;
    if (owner != null) TelephonyChannel.clearEventHandler(owner);
  }

  void Function() subscribeNetwork(NativeNetworkHandler handler) {
    final key = Object();
    _networkHandlers[key] = handler;
    return () => _networkHandlers.remove(key);
  }
}
