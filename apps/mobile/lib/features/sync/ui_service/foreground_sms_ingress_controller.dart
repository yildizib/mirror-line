import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';

final foregroundSmsIngressControllerProvider =
    Provider<ForegroundSmsIngressController>(
      (ref) => ForegroundSmsIngressController(
        ref.read(foregroundSmsIngressServiceProvider),
      ),
    );

class ForegroundSmsIngressController {
  ForegroundSmsIngressController(this._service);
  final ForegroundSmsIngressService _service;
  void foreground(bool value) => _service.foreground(value);
}
