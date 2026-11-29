import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/facade/source_permissions_facade.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';

export 'package:mirrorline/features/home/facade/source_permissions_facade.dart'
    show SourcePermission, sourcePermissionsFacadeProvider;

final sourcePermissionStatusProvider =
    FutureProvider.autoDispose<Map<SourcePermission, bool>>(
      (ref) => ref.read(sourcePermissionsFacadeProvider).check(),
    );

final sourceMainNameProvider = FutureProvider.autoDispose<String?>((ref) async {
  final devices = await ref.read(accountControllerProvider).accountDevices();
  if (devices == null) return null;
  final mains = devices.where(
    (device) =>
        device.role.toUpperCase() == 'MAIN' &&
        device.status.toUpperCase() == 'ACTIVE',
  );
  if (mains.length != 1 || mains.single.displayName.trim().isEmpty) return null;
  return mains.single.displayName;
});
