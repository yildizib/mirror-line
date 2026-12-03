import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/native_event_ingress_service.dart';

final nativeEventIngressControllerProvider =
    Provider<NativeEventIngressController>(
      (ref) => NativeEventIngressController(
        ref.read(nativeEventIngressServiceProvider),
      ),
    );

class NativeEventIngressController {
  NativeEventIngressController(this._service);
  final NativeEventIngressService _service;
  Object start() => _service.start();
  void stop(Object owner) => _service.stop(owner);
}
