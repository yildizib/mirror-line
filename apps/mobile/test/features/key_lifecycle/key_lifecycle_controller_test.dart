import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller.dart';

class _Actions implements KeyLifecycleActions {
  _Actions(this.value);

  DeviceKeyLifecycleState value;
  Object? failure;
  final acknowledgements = <(String, bool)>[];
  final rotationReasons = <KeyRotationReason>[];
  var stateCalls = 0;
  var synchronizeCalls = 0;
  var rotateCalls = 0;
  var acknowledgeCalls = 0;
  Completer<DeviceKeyLifecycleState>? delayedState;
  Future<DeviceKeyLifecycleState> Function()? onRotate;
  Future<void> Function()? onAcknowledge;

  @override
  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  }) async {
    acknowledgeCalls++;
    if (failure != null) throw failure!;
    if (onAcknowledge != null) return onAcknowledge!();
    acknowledgements.add((rotationId, recoveryComparisonConfirmed));
  }

  @override
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) async {
    rotateCalls++;
    if (failure != null) throw failure!;
    rotationReasons.add(reason);
    if (onRotate != null) return onRotate!();
    return value;
  }

  @override
  Future<DeviceKeyLifecycleState> rotateIfDue() =>
      rotate(KeyRotationReason.scheduled);

  @override
  Future<DeviceKeyLifecycleState> state() {
    stateCalls++;
    if (failure != null) return Future.error(failure!);
    return delayedState?.future ?? Future.value(value);
  }

  @override
  Future<DeviceKeyLifecycleState> synchronize() {
    synchronizeCalls++;
    return state();
  }
}

DeviceKeyLifecycleState _state({bool recovery = false, String? pending}) =>
    DeviceKeyLifecycleState(
      activeKeyVersion: 1,
      recoveryRequired: recovery,
      pendingRotationId: pending,
      keys: const [
        DevicePublicKeyVersion(
          keyVersion: 1,
          status: DeviceKeyStatus.active,
          signingPublicKey: 'public-signing',
          encryptionPublicKey: 'public-encryption',
        ),
      ],
    );

void main() {
  test(
    'background failures are redacted and cannot interrupt a mutation',
    () async {
      final pending = Completer<DeviceKeyLifecycleState>();
      final actions = _Actions(_state())..onRotate = () => pending.future;
      final controller = KeyLifecycleController(actions);
      controller.reportBackgroundFailure(
        const KeyLifecycleException('untrusted server detail'),
      );
      expect(controller.state.failure?.code, 'KEY_LIFECYCLE_UNAVAILABLE');
      final rotation = controller.rotateManual();
      controller.reportBackgroundFailure(
        const KeyLifecycleException('NETWORK_UNAVAILABLE'),
      );
      expect(controller.state.isWorking, isTrue);
      expect(controller.state.failure, isNull);
      pending.complete(_state());
      await rotation;
      expect(controller.state.phase, KeyLifecycleUiPhase.ready);
      controller.dispose();
      expect(
        () => controller.reportBackgroundFailure(
          const KeyLifecycleException('NETWORK_UNAVAILABLE'),
        ),
        returnsNormally,
      );
    },
  );

  test(
    'load maps ready, pending, and recovery states without facade access',
    () async {
      final actions = _Actions(_state());
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.state.phase, KeyLifecycleUiPhase.ready);

      actions.value = _state(pending: 'rotation-1');
      await controller.refresh();
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);

      actions.value = _state(recovery: true);
      await controller.rotateEmergency();
      expect(controller.state.phase, KeyLifecycleUiPhase.recovery);
    },
  );

  test(
    'poll and scheduled actions preserve their typed rotation semantics',
    () async {
      final actions = _Actions(_state());
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);

      expect(controller.state.phase, KeyLifecycleUiPhase.loading);
      await controller.pollRefresh();
      await controller.rotateIfDue();

      expect(controller.state.isLoading, isFalse);
      expect(controller.state.hasPendingRotation, isFalse);
      expect(actions.rotationReasons, [KeyRotationReason.scheduled]);
    },
  );

  test(
    'manual/emergency actions and peer acknowledgement use typed inputs',
    () async {
      final actions = _Actions(_state());
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);

      await controller.rotateManual();
      await controller.rotateEmergency();
      await controller.acknowledgePeerRotation(
        'peer-rotation',
        recoveryComparisonConfirmed: true,
      );

      expect(actions.acknowledgements, [('peer-rotation', true)]);
      expect(controller.state.phase, KeyLifecycleUiPhase.ready);
    },
  );

  test('only stable lifecycle failures reach UI state', () async {
    final actions = _Actions(_state())
      ..failure = const KeyLifecycleException('KEY_RECOVERY_REQUIRED');
    final controller = KeyLifecycleController(actions);
    addTearDown(controller.dispose);

    await controller.rotateManual();
    expect(controller.state.phase, KeyLifecycleUiPhase.failed);
    expect(controller.state.failure!.code, 'KEY_RECOVERY_REQUIRED');

    actions.failure = StateError('token=super-secret');
    await controller.refresh();
    expect(controller.state.failure!.code, 'KEY_LIFECYCLE_UNAVAILABLE');
  });

  test(
    'acknowledgement failure and refresh failure retain only stable codes',
    () async {
      final actions = _Actions(_state())
        ..onAcknowledge = () =>
            Future.error(const KeyLifecycleException('KEY_RECOVERY_REQUIRED'));
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);

      await controller.acknowledgePeerRotation(
        'emergency-peer',
        recoveryComparisonConfirmed: false,
      );
      expect(controller.state.failure!.code, 'KEY_RECOVERY_REQUIRED');

      actions
        ..onAcknowledge = null
        ..failure = StateError('raw HTTP response');
      await controller.acknowledgePeerRotation(
        'ordinary-peer',
        recoveryComparisonConfirmed: true,
      );
      expect(controller.state.failure!.code, 'KEY_LIFECYCLE_UNAVAILABLE');
    },
  );

  test(
    'overlapping refresh rotate and acknowledgement ignore stale completion',
    () async {
      final delayedRefresh = Completer<DeviceKeyLifecycleState>();
      final actions = _Actions(_state())..delayedState = delayedRefresh;
      final controller = KeyLifecycleController(actions);
      addTearDown(controller.dispose);

      final refreshing = controller.refresh();
      actions
        ..delayedState = null
        ..value = _state(pending: 'rotation-wins');
      final rotating = controller.rotateEmergency();
      expect(controller.state.phase, KeyLifecycleUiPhase.emergency);
      expect(controller.state.isWorking, isTrue);

      await rotating;
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);
      expect(controller.state.isWorking, isFalse);

      delayedRefresh.complete(_state(recovery: true));
      await refreshing;
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);

      final delayedAck = Completer<void>();
      actions.onAcknowledge = () => delayedAck.future;
      final acknowledging = controller.acknowledgePeerRotation(
        'rotation',
        recoveryComparisonConfirmed: true,
      );
      final duplicate = controller.rotateManual();
      expect(controller.state.isWorking, isTrue);
      delayedAck.complete();
      await acknowledging;
      await duplicate;
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);
      expect(actions.acknowledgeCalls, 1);
      expect(actions.rotateCalls, 1);
    },
  );

  test(
    'post-dispose actions are no-ops and unknown lifecycle codes redact',
    () async {
      final actions = _Actions(_state());
      final controller = KeyLifecycleController(actions);
      controller.dispose();

      await controller.load();
      await controller.refresh();
      await controller.rotateManual();
      await controller.rotateIfDue();
      await controller.rotateEmergency();
      await controller.acknowledgePeerRotation(
        'rotation',
        recoveryComparisonConfirmed: true,
      );
      expect(actions.stateCalls, 0);
      expect(actions.synchronizeCalls, 0);
      expect(actions.rotateCalls, 0);
      expect(actions.acknowledgeCalls, 0);

      final active = KeyLifecycleController(
        _Actions(_state())
          ..failure = const KeyLifecycleException('server: raw'),
      );
      addTearDown(active.dispose);
      await active.rotateManual();
      expect(active.state.failure!.code, 'KEY_LIFECYCLE_UNAVAILABLE');
    },
  );

  test(
    'stale and disposed in-flight work cannot overwrite current UI state',
    () async {
      final staleCompleter = Completer<DeviceKeyLifecycleState>();
      final actions = _Actions(_state())..delayedState = staleCompleter;
      final controller = KeyLifecycleController(actions);
      final stale = controller.load();

      actions.delayedState = null;
      actions.value = _state(pending: 'new');
      await controller.refresh();
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);

      staleCompleter.complete(_state(recovery: true));
      await stale;
      expect(controller.state.phase, KeyLifecycleUiPhase.pending);

      final delayed = Completer<DeviceKeyLifecycleState>();
      actions.delayedState = delayed;
      final disposed = controller.load();
      controller.dispose();
      delayed.complete(_state(recovery: true));
      await disposed;
    },
  );
}
