import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as platform;
import 'package:mirrorline/core/telephony/telephony_channel.dart';
import 'package:mirrorline/core/platform/platform_capabilities.dart';

enum PermissionKind { notifications, calls, sms, contacts, battery, appAccess }

enum PermissionState {
  granted,
  denied,
  permanentlyDenied,
  unknown,
  unavailable,
}

/// Result of one user-requested Source permission action.
class PermissionActionResult {
  const PermissionActionResult({
    required this.state,
    this.failed = false,
    this.openedSettings = false,
  });
  final PermissionState state;
  final bool failed;
  final bool openedSettings;
}

abstract interface class PermissionStatusGateway {
  Future<PermissionState> status(PermissionKind kind);
  Future<void> requestNotifications();
  Future<void> requestCalls();
  Future<void> requestSms();
  Future<void> requestSourceNotifications();
  Future<void> requestContacts();
  Future<bool> openSettings();
  Future<bool> openNotificationAccessSettings();
}

class SystemPermissionStatusGateway implements PermissionStatusGateway {
  const SystemPermissionStatusGateway();

  static const _channel = MethodChannel(
    'io.github.yildizib.mirrorline/telephony',
  );

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return PermissionState.unavailable;
    }
    if (kind == PermissionKind.appAccess) {
      try {
        final enabled = await _channel.invokeMethod<bool>(
          'isNotificationListenerEnabled',
        );
        return enabled == null
            ? PermissionState.unknown
            : enabled
            ? PermissionState.granted
            : PermissionState.denied;
      } catch (_) {
        return PermissionState.unknown;
      }
    }
    final permission = switch (kind) {
      PermissionKind.notifications => platform.Permission.notification,
      PermissionKind.calls => platform.Permission.phone,
      PermissionKind.sms => platform.Permission.sms,
      PermissionKind.contacts => platform.Permission.contacts,
      PermissionKind.battery => platform.Permission.ignoreBatteryOptimizations,
      PermissionKind.appAccess => throw StateError('handled above'),
    };
    try {
      final result = await permission.status;
      if (result.isGranted) return PermissionState.granted;
      if (result.isPermanentlyDenied) return PermissionState.permanentlyDenied;
      if (result.isDenied) return PermissionState.denied;
      return PermissionState.unknown;
    } catch (_) {
      return PermissionState.unknown;
    }
  }

  @override
  Future<void> requestNotifications() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await platform.Permission.notification.request();
    }
  }

  @override
  Future<void> requestCalls() => _requestSource(platform.Permission.phone);

  @override
  Future<void> requestSms() => _requestSource(platform.Permission.sms);

  @override
  Future<void> requestSourceNotifications() =>
      _requestSource(platform.Permission.notification);

  @override
  Future<void> requestContacts() =>
      _requestSource(platform.Permission.contacts);

  Future<void> _requestSource(platform.Permission permission) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError('Source permissions are unavailable');
    }
    await permission.request();
  }

  @override
  Future<bool> openSettings() async {
    if (!PlatformCapabilities.current().supportsAppSettings) return false;
    return platform.openAppSettings();
  }

  @override
  Future<bool> openNotificationAccessSettings() async {
    return await TelephonyChannel.openNotificationListenerSettingsResult() ==
        PlatformActionResult.opened;
  }
}

final permissionStatusFacadeProvider = Provider<PermissionStatusFacade>(
  (ref) => const PermissionStatusFacade(SystemPermissionStatusGateway()),
);

class PermissionStatusFacade {
  const PermissionStatusFacade(this.gateway);
  final PermissionStatusGateway gateway;

  Future<Map<PermissionKind, PermissionState>> check(bool isMain) async {
    final kinds = isMain
        ? [PermissionKind.notifications]
        : PermissionKind.values;
    final entries = await Future.wait(
      kinds.map((kind) async {
        try {
          return MapEntry(kind, await gateway.status(kind));
        } catch (_) {
          return MapEntry(kind, PermissionState.unknown);
        }
      }),
    );
    return Map.fromEntries(entries);
  }

  Future<PermissionState> batteryStatus() async {
    try {
      return await gateway.status(PermissionKind.battery);
    } catch (_) {
      return PermissionState.unknown;
    }
  }

  Future<PermissionState> appAccessStatus() async {
    try {
      return await gateway.status(PermissionKind.appAccess);
    } catch (_) {
      return PermissionState.unknown;
    }
  }

  Future<void> requestNotifications() async {
    try {
      await gateway.requestNotifications();
    } catch (_) {
      // Refresh will report the actual state, or unknown if it cannot be read.
    }
  }

  /// Re-check before acting so a stale Settings screen cannot request an
  /// unavailable permission or imply that launching a prompt granted it.
  Future<PermissionActionResult> requestSource(PermissionKind kind) async {
    if (kind == PermissionKind.appAccess || kind == PermissionKind.battery) {
      return const PermissionActionResult(state: PermissionState.unavailable);
    }
    PermissionState current;
    try {
      current = await gateway.status(kind);
    } catch (_) {
      return const PermissionActionResult(
        state: PermissionState.unknown,
        failed: true,
      );
    }
    if (current == PermissionState.permanentlyDenied) {
      try {
        final opened = await gateway.openSettings();
        return PermissionActionResult(
          state: current,
          openedSettings: opened,
          failed: !opened,
        );
      } catch (_) {
        return PermissionActionResult(state: current, failed: true);
      }
    }
    if (current != PermissionState.denied) {
      return PermissionActionResult(state: current);
    }
    try {
      switch (kind) {
        case PermissionKind.notifications:
          await gateway.requestSourceNotifications();
        case PermissionKind.calls:
          await gateway.requestCalls();
        case PermissionKind.sms:
          await gateway.requestSms();
        case PermissionKind.contacts:
          await gateway.requestContacts();
        case PermissionKind.battery:
        case PermissionKind.appAccess:
          throw StateError('Not a runtime permission');
      }
      return PermissionActionResult(state: await gateway.status(kind));
    } catch (_) {
      return const PermissionActionResult(
        state: PermissionState.unknown,
        failed: true,
      );
    }
  }

  Future<bool> requestCalls() async {
    try {
      await gateway.requestCalls();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestSms() async {
    try {
      await gateway.requestSms();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestSourceNotifications() async {
    try {
      await gateway.requestSourceNotifications();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestContacts() async {
    try {
      await gateway.requestContacts();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openSettings() async {
    try {
      return await gateway.openSettings();
    } catch (_) {
      return false;
    }
  }

  Future<bool> openNotificationAccessSettings() async {
    try {
      return await gateway.openNotificationAccessSettings();
    } catch (_) {
      return false;
    }
  }
}
