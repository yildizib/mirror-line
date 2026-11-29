import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

enum SourcePermission { calls, sms, service, contacts }

final sourcePermissionsFacadeProvider = Provider<SourcePermissionsFacade>(
  (ref) => const SourcePermissionsFacade(),
);

class SourcePermissionsFacade {
  const SourcePermissionsFacade();

  Future<Map<SourcePermission, bool>> check() async {
    final permissions = {
      SourcePermission.calls: Permission.phone,
      SourcePermission.sms: Permission.sms,
      SourcePermission.service: Permission.notification,
      SourcePermission.contacts: Permission.contacts,
    };
    final results = <SourcePermission, bool>{};
    for (final entry in permissions.entries) {
      results[entry.key] = await entry.value.isGranted;
    }
    return results;
  }
}
