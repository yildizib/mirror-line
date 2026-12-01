import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart'
    show PermissionState;

enum SourcePermission { calls, sms, service, contacts }

final sourcePermissionsFacadeProvider = Provider<SourcePermissionsFacade>(
  (ref) => const SourcePermissionsFacade(),
);

class SourcePermissionsFacade {
  const SourcePermissionsFacade({this.capabilities});
  final PlatformCapabilities? capabilities;

  Future<Map<SourcePermission, PermissionState>> check() async {
    if (!(capabilities ?? PlatformCapabilities.current())
        .supportsAndroidFeatures) {
      return {
        for (final kind in SourcePermission.values)
          kind: PermissionState.unavailable,
      };
    }
    final permissions = {
      SourcePermission.calls: Permission.phone,
      SourcePermission.sms: Permission.sms,
      SourcePermission.service: Permission.notification,
      SourcePermission.contacts: Permission.contacts,
    };
    final results = <SourcePermission, PermissionState>{};
    for (final entry in permissions.entries) {
      try {
        final status = await entry.value.status;
        results[entry.key] = status.isGranted
            ? PermissionState.granted
            : status.isPermanentlyDenied
            ? PermissionState.permanentlyDenied
            : status.isDenied
            ? PermissionState.denied
            : PermissionState.unknown;
      } catch (_) {
        results[entry.key] = PermissionState.unknown;
      }
    }
    return results;
  }
}
