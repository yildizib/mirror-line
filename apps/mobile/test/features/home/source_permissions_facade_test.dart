import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';
import 'package:mirrorline/features/home/facade/source_permissions_facade.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:permission_handler/permission_handler.dart' as platform;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'unsupported platforms are unavailable without permission calls',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        fail('unsupported platform requested permissions');
      });
      for (final target in TargetPlatform.values.where(
        (target) => target != TargetPlatform.android,
      )) {
        final result = await SourcePermissionsFacade(
          capabilities: PlatformCapabilities(platform: target, isWeb: false),
        ).check();
        expect(result.values, everyElement(PermissionState.unavailable));
      }
      final web = await const SourcePermissionsFacade(
        capabilities: PlatformCapabilities(
          platform: TargetPlatform.android,
          isWeb: true,
        ),
      ).check();
      expect(web.values, everyElement(PermissionState.unavailable));
    },
  );

  for (final state in [
    PermissionState.granted,
    PermissionState.denied,
    PermissionState.unknown,
    PermissionState.unavailable,
  ]) {
    test('Android maps listener access $state independently', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => platform.PermissionStatus.granted.index,
      );
      final gateway = _AccessGateway(state);
      final result = await SourcePermissionsFacade(
        capabilities: const PlatformCapabilities(
          platform: TargetPlatform.android,
          isWeb: false,
        ),
        permissionStatus: PermissionStatusFacade(gateway),
      ).check();
      expect(result[SourcePermission.apps], state);
      expect(gateway.accessReads, 1);
      expect(result[SourcePermission.service], PermissionState.granted);
    });
  }

  test('non-Android does not query listener access', () async {
    final gateway = _AccessGateway(PermissionState.granted);
    final result = await SourcePermissionsFacade(
      capabilities: const PlatformCapabilities(
        platform: TargetPlatform.iOS,
        isWeb: false,
      ),
      permissionStatus: PermissionStatusFacade(gateway),
    ).check();
    expect(result[SourcePermission.apps], PermissionState.unavailable);
    expect(gateway.accessReads, 0);
  });

  test('Android retains actual granted and denied statuses', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'checkPermissionStatus');
      if (call.arguments == platform.Permission.phone.value) {
        return platform.PermissionStatus.denied.index;
      }
      if (call.arguments == platform.Permission.sms.value) {
        return platform.PermissionStatus.permanentlyDenied.index;
      }
      return platform.PermissionStatus.granted.index;
    });
    final result = await const SourcePermissionsFacade(
      capabilities: PlatformCapabilities(
        platform: TargetPlatform.android,
        isWeb: false,
      ),
    ).check();
    expect(result[SourcePermission.calls], PermissionState.denied);
    expect(result[SourcePermission.sms], PermissionState.permanentlyDenied);
    expect(result[SourcePermission.service], PermissionState.granted);
    expect(result[SourcePermission.contacts], PermissionState.granted);
  });
}

class _AccessGateway implements PermissionStatusGateway {
  _AccessGateway(this.access);
  final PermissionState access;
  int accessReads = 0;

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    if (kind == PermissionKind.appAccess) {
      accessReads++;
      return access;
    }
    return PermissionState.granted;
  }

  @override
  Future<bool> openNotificationAccessSettings() async => false;
  @override
  Future<bool> openSettings() async => false;
  @override
  Future<void> requestSourceNotifications() async {}

  @override
  Future<void> requestContacts() async {}

  @override
  Future<void> requestCalls() async {}

  @override
  Future<void> requestSms() async {}

  @override
  Future<void> requestNotifications() async {}
}
