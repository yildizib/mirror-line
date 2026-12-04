import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';

/// Unwired composition. A fresh policy must be captured for each scan.
final mainObservationPolicyServiceProvider =
    Provider<MainObservationPolicyService>(
      (ref) => MainObservationPolicyService(
        account: ref.read(accountSessionFacadeProvider),
        keys: () => ref.read(keyLifecycleFacadeProvider.future),
      ),
    );

// ignore_for_file: prefer_initializing_formals

class MainObservationPolicyService {
  MainObservationPolicyService({
    required AccountSessionFacade account,
    required Future<KeyLifecycleFacade?> Function() keys,
    DateTime Function()? clock,
  }) : _account = account,
       _keys = keys,
       _clock = clock ?? DateTime.now;
  final AccountSessionFacade _account;
  final Future<KeyLifecycleFacade?> Function() _keys;
  final DateTime Function() _clock;

  Future<MainObservationScanPolicy?> capture({
    required String ownerUserId,
    required String ownerDeviceId,
  }) async {
    try {
      final fence = await _account.captureAuthenticatedSession(
        userId: ownerUserId,
        deviceId: ownerDeviceId,
      );
      if (fence == null) return null;
      final policy = MainObservationScanPolicy._(
        _account,
        _keys,
        _clock,
        ownerUserId,
        ownerDeviceId,
        fence,
      );
      try {
        await policy.beforeRequest();
        return policy;
      } catch (_) {
        return null;
      }
    } catch (_) {
      return null;
    }
  }
}

/// Guard for one captured scan. A signed purpose is a Source declaration, not
/// proof of current remote consent. Every callback rechecks local authority.
class MainObservationScanPolicy {
  MainObservationScanPolicy._(
    this._account,
    this._keys,
    this._clock,
    this._user,
    this._device,
    this._session,
  );
  final AccountSessionFacade _account;
  final Future<KeyLifecycleFacade?> Function() _keys;
  final DateTime Function() _clock;
  final String _user, _device;
  final AuthenticatedSessionFence _session;
  bool localCurrent() => _account.authenticatedSessionInMemoryCurrent(_session);
  Future<void> _checkSession() async {
    if (!await _account.authenticatedSessionCurrent(_session)) {
      throw StateError('Main session unavailable');
    }
  }

  Future<List<AccountDevice>> _devices() async {
    await _checkSession();
    final result = await _account.listDevices();
    if (result is! AccountSuccess<List<AccountDevice>>) {
      throw StateError('Devices unavailable');
    }
    await _checkSession();
    final local = result.value.where(
      (d) => d.deviceId == _device && d.role == 'MAIN' && d.status == 'ACTIVE',
    );
    if (local.length != 1) throw StateError('Main unavailable');
    return result.value;
  }

  Future<void> beforeRequest() async {
    await _devices();
  }

  Future<bool> authorizeCompaction({
    required String ownerUserId,
    required String mainDeviceId,
    required String sourceDeviceId,
  }) async {
    try {
      if (ownerUserId != _user ||
          mainDeviceId != _device ||
          sourceDeviceId.isEmpty ||
          sourceDeviceId == _device) {
        return false;
      }
      final devices = await _devices();
      return devices
              .where(
                (d) =>
                    d.deviceId == sourceDeviceId &&
                    d.role == 'SOURCE' &&
                    d.status == 'ACTIVE',
              )
              .length ==
          1;
    } catch (_) {
      return false;
    }
  }

  ObservationAuthorization get authorize => _authorization(callUpdates: false);

  /// Separate unwired policy for status/info staging; no ACK authority.
  ObservationAuthorization get authorizeCallUpdate =>
      _authorization(callUpdates: true);

  ObservationAuthorization _authorization({required bool callUpdates}) =>
      ({
        required envelope,
        required observedAt,
        required notAfter,
        required purpose,
      }) async {
        try {
          final type = switch (purpose) {
            ObservationPurpose.callObservation =>
              RelayCallObservation.messageType,
            ObservationPurpose.smsObservation =>
              RelaySmsIncomingPayload.messageType,
          };
          final maximum = switch (purpose) {
            ObservationPurpose.callObservation =>
              RelayCallObservation.maxValidityMs,
            ObservationPurpose.smsObservation =>
              RelaySmsIncomingPayload.maxValidityMs,
          };
          bool validTime() =>
              observedAt >= 0 &&
              notAfter > observedAt &&
              notAfter - observedAt <= maximum &&
              notAfter > _clock().millisecondsSinceEpoch &&
              observedAt <=
                  _clock()
                      .add(const Duration(minutes: 5))
                      .millisecondsSinceEpoch;
          final allowedType = callUpdates
              ? purpose == ObservationPurpose.callObservation &&
                    (envelope.messageType == RelayCallStatus.messageType ||
                        envelope.messageType == RelayCallInfo.messageType)
              : envelope.messageType == type;
          if (!validTime() ||
              !allowedType ||
              envelope.senderUserId != _user ||
              envelope.recipientUserId != _user ||
              envelope.recipientDeviceId != _device ||
              envelope.senderDeviceId == _device ||
              envelope.senderDeviceId.isEmpty) {
            return false;
          }
          final devices = await _devices();
          if (devices
                  .where(
                    (d) =>
                        d.deviceId == envelope.senderDeviceId &&
                        d.role == 'SOURCE' &&
                        d.status == 'ACTIVE',
                  )
                  .length !=
              1) {
            return false;
          }
          final keys = await _keys();
          if (keys == null ||
              keys.userId != _user ||
              keys.deviceId != _device) {
            return false;
          }
          await keys.trustedPeerKey(
            envelope.senderDeviceId,
            verificationVersion: envelope.senderKeyVersion,
          );
          final fresh = await _devices();
          if (fresh
                  .where(
                    (d) =>
                        d.deviceId == envelope.senderDeviceId &&
                        d.role == 'SOURCE' &&
                        d.status == 'ACTIVE',
                  )
                  .length !=
              1) {
            return false;
          }
          return validTime();
        } catch (_) {
          return false;
        }
      };
}
