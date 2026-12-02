import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/pairing/facade/camera_permission_facade.dart';
import 'package:mirrorline/features/pairing/ui_service/camera_permission_controller.dart';
import 'package:permission_handler/permission_handler.dart' as platform;

class _Gateway implements CameraPermissionGateway {
  CameraPermissionState value = CameraPermissionState.denied;
  int reads = 0;
  int settings = 0;
  bool opened = false;
  bool throwStatus = false;
  Completer<CameraPermissionState>? pending;

  @override
  Future<CameraPermissionState> status() async {
    reads++;
    if (throwStatus) throw StateError('status failed');
    final wait = pending;
    pending = null;
    return wait == null ? value : wait.future;
  }

  @override
  Future<bool> openSettings() async {
    settings++;
    return opened;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const system = SystemCameraPermissionGateway();
  const facade = CameraPermissionFacade(system);

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final target in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'system camera status maps OS results on $target without requesting',
      () async {
        debugDefaultTargetPlatformOverride = target;
        var response = platform.PermissionStatus.granted;
        final methods = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          methods.add(call.method);
          expect(call.method, 'checkPermissionStatus');
          expect(call.arguments, platform.Permission.camera.value);
          return response.index;
        });
        for (final entry in {
          platform.PermissionStatus.granted: CameraPermissionState.granted,
          platform.PermissionStatus.denied: CameraPermissionState.denied,
          platform.PermissionStatus.permanentlyDenied:
              CameraPermissionState.permanentlyDenied,
          platform.PermissionStatus.restricted: CameraPermissionState.unknown,
        }.entries) {
          response = entry.key;
          expect(await facade.status(), entry.value);
        }
        expect(methods, everyElement('checkPermissionStatus'));
      },
    );
  }

  test('unsupported platform does not invoke permission plugin', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => fail('unexpected plugin call'),
    );
    expect(await facade.status(), CameraPermissionState.unavailable);
    expect(await facade.openSettings(), isFalse);
  });

  test('system settings and plugin exceptions produce safe results', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'checkPermissionStatus') {
        throw PlatformException(code: 'status-failed');
      }
      expect(call.method, 'openAppSettings');
      return false;
    });
    expect(await facade.status(), CameraPermissionState.unknown);
    expect(await facade.openSettings(), isFalse);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'openAppSettings');
      return true;
    });
    expect(await facade.openSettings(), isTrue);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'settings-failed');
    });
    expect(await facade.openSettings(), isFalse);
  });

  test('reads actual status and reports failed settings', () async {
    final gateway = _Gateway();
    final controller = CameraPermissionController(
      CameraPermissionFacade(gateway),
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.state, CameraPermissionState.denied);
    await controller.openSettings();
    expect(controller.settingsFailed, isTrue);
    expect(gateway.settings, 1);
    gateway.value = CameraPermissionState.granted;
    await controller.refresh();
    expect(controller.state, CameraPermissionState.granted);
    gateway.throwStatus = true;
    await controller.refresh();
    expect(controller.state, CameraPermissionState.unknown);
  });

  test(
    'resume refresh queued during read; disposed reads cannot update',
    () async {
      final gateway = _Gateway()..pending = Completer<CameraPermissionState>();
      final pending = gateway.pending!;
      final controller = CameraPermissionController(
        CameraPermissionFacade(gateway),
      );
      final first = controller.refresh();
      await controller.refresh();
      gateway.value = CameraPermissionState.permanentlyDenied;
      pending.complete(CameraPermissionState.denied);
      await first;
      expect(gateway.reads, 2);
      expect(controller.state, CameraPermissionState.permanentlyDenied);
      gateway.pending = Completer<CameraPermissionState>();
      final last = gateway.pending!;
      final later = controller.refresh();
      controller.dispose();
      last.complete(CameraPermissionState.granted);
      await later;
      expect(controller.state, CameraPermissionState.permanentlyDenied);
    },
  );
}
