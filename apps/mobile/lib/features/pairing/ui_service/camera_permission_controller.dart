import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/pairing/facade/camera_permission_facade.dart';

export 'package:mirrorline/features/pairing/facade/camera_permission_facade.dart'
    show CameraPermissionState;

final cameraPermissionFacadeProvider = Provider<CameraPermissionFacade>(
  (ref) => const CameraPermissionFacade(SystemCameraPermissionGateway()),
);

final cameraPermissionControllerProvider =
    ChangeNotifierProvider.autoDispose<CameraPermissionController>(
      (ref) =>
          CameraPermissionController(ref.read(cameraPermissionFacadeProvider)),
    );

/// Reads camera status but never requests access; the scanner owns the prompt.
class CameraPermissionController extends ChangeNotifier {
  CameraPermissionController(this._facade);
  final CameraPermissionFacade _facade;
  CameraPermissionState state = CameraPermissionState.unknown;
  bool busy = false;
  bool settingsFailed = false;
  bool _disposed = false;
  bool _pendingRefresh = false;
  int _generation = 0;

  Future<void> refresh() async {
    if (_disposed) return;
    if (busy) {
      _pendingRefresh = true;
      return;
    }
    final generation = _begin();
    await _finishRead(generation);
  }

  Future<void> openSettings() async {
    if (busy || _disposed) return;
    final generation = _begin();
    settingsFailed = false;
    final opened = await _facade.openSettings();
    if (!_current(generation)) return;
    settingsFailed = !opened;
    await _finishRead(generation);
  }

  int _begin() {
    busy = true;
    final generation = ++_generation;
    notifyListeners();
    return generation;
  }

  Future<void> _finishRead(int generation) async {
    final value = await _facade.status();
    if (!_current(generation)) return;
    state = value;
    busy = false;
    notifyListeners();
    if (_pendingRefresh && !_disposed) {
      _pendingRefresh = false;
      await refresh();
    }
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
