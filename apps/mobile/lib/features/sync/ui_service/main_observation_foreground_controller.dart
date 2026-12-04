import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/service/main_observation_foreground_service.dart';

final mainObservationForegroundControllerProvider =
    Provider<MainObservationForegroundController>(
      (ref) => MainObservationForegroundController(
        ref.read(mainObservationForegroundServiceProvider),
      ),
    );

class MainObservationForegroundController {
  MainObservationForegroundController(this._service);
  final MainObservationForegroundService _service;
  void foreground(bool value) => _service.foreground(value);
}
