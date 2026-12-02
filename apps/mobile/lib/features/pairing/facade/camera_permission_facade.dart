import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' as platform;

enum CameraPermissionState {
  unknown,
  granted,
  denied,
  permanentlyDenied,
  unavailable,
}

abstract interface class CameraPermissionGateway {
  Future<CameraPermissionState> status();
  Future<bool> openSettings();
}

class SystemCameraPermissionGateway implements CameraPermissionGateway {
  const SystemCameraPermissionGateway();

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<CameraPermissionState> status() async {
    if (!_supported) return CameraPermissionState.unavailable;
    final value = await platform.Permission.camera.status;
    if (value.isGranted) return CameraPermissionState.granted;
    if (value.isPermanentlyDenied) {
      return CameraPermissionState.permanentlyDenied;
    }
    if (value.isDenied) return CameraPermissionState.denied;
    return CameraPermissionState.unknown;
  }

  @override
  Future<bool> openSettings() async =>
      _supported && await platform.openAppSettings();
}

class CameraPermissionFacade {
  const CameraPermissionFacade(this._gateway);
  final CameraPermissionGateway _gateway;

  Future<CameraPermissionState> status() async {
    try {
      return await _gateway.status();
    } catch (_) {
      return CameraPermissionState.unknown;
    }
  }

  Future<bool> openSettings() async {
    try {
      return await _gateway.openSettings();
    } catch (_) {
      return false;
    }
  }
}
