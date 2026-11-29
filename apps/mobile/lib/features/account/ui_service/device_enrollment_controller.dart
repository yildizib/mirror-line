import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/device_enrollment_facade.dart';

enum DeviceEnrollmentRole { main, source }

/// UI-service boundary for device enrollment. It deliberately exposes no keys,
/// enrollment proof, or server token.
class DeviceEnrollmentController {
  DeviceEnrollmentController(this._facade);

  final DeviceEnrollmentFacade _facade;

  Future<AccountResult<void>> enroll({
    required DeviceEnrollmentChallenge challenge,
    required DeviceEnrollmentRole role,
    required String displayName,
  }) => _facade.enroll(
    challenge: challenge,
    role: role == DeviceEnrollmentRole.main
        ? EnrollmentRole.main
        : EnrollmentRole.source,
    platform: 'android',
    appVersion: '0.4.0',
    displayName: displayName,
  );
}

final deviceEnrollmentControllerProvider = Provider<DeviceEnrollmentController>(
  (ref) => DeviceEnrollmentController(ref.read(deviceEnrollmentFacadeProvider)),
);
