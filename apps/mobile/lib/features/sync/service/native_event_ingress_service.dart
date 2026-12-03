import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';

final nativeEventIngressServiceProvider = Provider<NativeEventIngressService>((
  ref,
) {
  final service = NativeEventIngressService(
    ref.read(nativeEventIngressFacadeProvider),
    (type, data) => ref.read(nativeProductEventDispatcherProvider)(type, data),
  );
  ref.onDispose(service.dispose);
  return service;
});

class NativeEventIngressService {
  NativeEventIngressService(this._facade, this._dispatch);
  final NativeEventIngressFacade _facade;
  final NativeProductEventDispatcher _dispatch;
  Object? _owner;
  Object start() {
    final owner = Object();
    _owner = owner;
    _facade.start(_dispatch);
    return owner;
  }

  void stop(Object owner) {
    if (!identical(_owner, owner)) return;
    dispose();
  }

  void dispose() {
    _owner = null;
    _facade.stop();
  }
}
