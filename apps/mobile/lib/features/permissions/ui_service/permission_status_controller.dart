import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';

export 'package:mirrorline/features/permissions/facade/permission_status_facade.dart'
    show
        PermissionActionResult,
        PermissionKind,
        PermissionState,
        permissionStatusFacadeProvider;

final permissionStatusProvider = FutureProvider.autoDispose
    .family<Map<PermissionKind, PermissionState>, bool>(
      (ref, isMain) => ref.read(permissionStatusFacadeProvider).check(isMain),
    );

final permissionActionsProvider = Provider<PermissionActions>(
  (ref) => PermissionActions(ref.read(permissionStatusFacadeProvider)),
);

class PermissionActions {
  PermissionActions(this._facade);
  final PermissionStatusFacade _facade;

  Future<PermissionActionResult> requestSource(PermissionKind kind) =>
      _facade.requestSource(kind);
  Future<void> requestNotifications() => _facade.requestNotifications();
  Future<bool> requestCalls() => _facade.requestCalls();
  Future<bool> requestSms() => _facade.requestSms();
  Future<bool> requestSourceNotifications() =>
      _facade.requestSourceNotifications();
  Future<bool> requestContacts() => _facade.requestContacts();
  Future<bool> openSettings() => _facade.openSettings();
  Future<bool> openNotificationAccessSettings() =>
      _facade.openNotificationAccessSettings();
}
