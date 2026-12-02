import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/facade/source_permissions_facade.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';

export 'package:mirrorline/features/home/facade/source_permissions_facade.dart'
    show SourcePermission, sourcePermissionsFacadeProvider;
export 'package:mirrorline/features/permissions/facade/permission_status_facade.dart'
    show PermissionState;
export 'package:mirrorline/features/settings/ui_service/settings_controller.dart'
    show SettingsActionResult;

import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart'
    show PermissionState;

final sourcePermissionStatusProvider =
    FutureProvider.autoDispose<Map<SourcePermission, PermissionState>>(
      (ref) => ref.read(sourcePermissionsFacadeProvider).check(),
    );

enum SourcePermissionFact {
  checking,
  granted,
  denied,
  permanentlyDenied,
  unknown,
  unavailable,
  readFailure,
}

class SourceStatusFacts {
  const SourceStatusFacts(this._permissions);

  final Map<SourcePermission, SourcePermissionFact> _permissions;

  SourcePermissionFact permission(SourcePermission permission) =>
      _permissions[permission] ?? SourcePermissionFact.unknown;

  bool get hasActionableDenial => _permissions.values.any(
    (fact) =>
        fact == SourcePermissionFact.denied ||
        fact == SourcePermissionFact.permanentlyDenied,
  );
}

final sourceStatusFactsProvider = Provider.autoDispose<SourceStatusFacts>((
  ref,
) {
  final result = ref.watch(sourcePermissionStatusProvider);
  // A refresh or failure must not expose the previous account's stale facts.
  if (result.isLoading || result.hasError) {
    final fact = result.isLoading
        ? SourcePermissionFact.checking
        : SourcePermissionFact.readFailure;
    return SourceStatusFacts({
      for (final p in SourcePermission.values) p: fact,
    });
  }
  final permissions =
      result.value ?? const <SourcePermission, PermissionState>{};
  return SourceStatusFacts({
    for (final p in SourcePermission.values)
      p: switch (permissions[p]) {
        PermissionState.granted => SourcePermissionFact.granted,
        PermissionState.denied => SourcePermissionFact.denied,
        PermissionState.permanentlyDenied =>
          SourcePermissionFact.permanentlyDenied,
        PermissionState.unavailable => SourcePermissionFact.unavailable,
        PermissionState.unknown || null => SourcePermissionFact.unknown,
      },
  });
});

final sourceNotificationAccessActionProvider =
    Provider<Future<SettingsActionResult> Function()>((ref) {
      return () async {
        try {
          return await ref
              .read(settingsControllerProvider)
              .openNotificationListenerSettings();
        } catch (_) {
          return SettingsActionResult.failed;
        }
      };
    });

final sourceMainNameProvider = FutureProvider.autoDispose<String?>((ref) async {
  final devices = await ref.read(accountControllerProvider).accountDevices();
  if (devices == null) throw StateError('Main information unavailable');
  final mains = devices.where(
    (device) =>
        device.role.toUpperCase() == 'MAIN' &&
        device.status.toUpperCase() == 'ACTIVE',
  );
  if (mains.length != 1 || mains.single.displayName.trim().isEmpty) return null;
  return mains.single.displayName.trim();
});
