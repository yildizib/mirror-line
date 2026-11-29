import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';

/// Narrow boundary injected by session composition. Widgets must depend on
/// [KeyLifecycleController] and never on [KeyLifecycleFacade].
abstract interface class KeyLifecycleActions {
  Future<DeviceKeyLifecycleState> state();
  Future<DeviceKeyLifecycleState> synchronize();
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason);
  Future<DeviceKeyLifecycleState> rotateIfDue();
  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  });
}

/// Adapts the product facade for [KeyLifecycleController] composition.
class KeyLifecycleFacadeActions implements KeyLifecycleActions {
  const KeyLifecycleFacadeActions(this._facade);

  final KeyLifecycleFacade _facade;

  @override
  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  }) => _facade.acknowledgePeerRotation(
    rotationId,
    recoveryComparisonConfirmed: recoveryComparisonConfirmed,
  );

  @override
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) =>
      _facade.rotate(reason);

  @override
  Future<DeviceKeyLifecycleState> rotateIfDue() => _facade.rotateIfDue();

  @override
  Future<DeviceKeyLifecycleState> state() => _facade.state();

  @override
  Future<DeviceKeyLifecycleState> synchronize() => _facade.synchronize();
}

enum KeyLifecycleUiPhase {
  loading,
  ready,
  pending,
  recovery,
  emergency,
  failed,
}

/// Presentation-safe error. Deliberately carries only a stable product code.
class KeyLifecycleUiFailure {
  const KeyLifecycleUiFailure(this.code);

  final String code;
}

class KeyLifecycleUiState {
  const KeyLifecycleUiState({
    this.lifecycle,
    this.failure,
    this.phase = KeyLifecycleUiPhase.loading,
    this.isWorking = false,
  });

  final DeviceKeyLifecycleState? lifecycle;
  final KeyLifecycleUiFailure? failure;
  final KeyLifecycleUiPhase phase;
  final bool isWorking;

  bool get isLoading => phase == KeyLifecycleUiPhase.loading;
  bool get needsRecovery => phase == KeyLifecycleUiPhase.recovery;
  bool get hasPendingRotation =>
      lifecycle?.pendingRotationId != null ||
      phase == KeyLifecycleUiPhase.pending;
}

/// UI-service lifecycle controller.
///
/// Call [load] after session composition, [refresh] for polling/reconnect,
/// [rotateManual] or [rotateEmergency] for user actions, and
/// [acknowledgePeerRotation] only after the UI has collected the required
/// comparison confirmation. A disposed or superseded action cannot update UI.
class KeyLifecycleController extends StateNotifier<KeyLifecycleUiState> {
  KeyLifecycleController(this._actions) : super(const KeyLifecycleUiState());

  final KeyLifecycleActions _actions;
  var _generation = 0;
  var _disposed = false;
  var _mutationInFlight = false;

  Future<void> load() => _runRead(operation: _actions.state, loading: true);

  Future<void> refresh() => _runRead(operation: _actions.synchronize);

  Future<void> pollRefresh() => refresh();

  /// Session scheduling reports only stable failures; an active user mutation
  /// owns its own completion and must not have its busy state overwritten.
  void reportBackgroundFailure(KeyLifecycleException error) {
    if (_disposed || _mutationInFlight) return;
    _failState(error);
  }

  Future<void> rotateManual() =>
      _runMutation(operation: () => _actions.rotate(KeyRotationReason.manual));

  Future<void> rotateIfDue() => _runMutation(operation: _actions.rotateIfDue);

  Future<void> rotateEmergency() => _runMutation(
    operation: () => _actions.rotate(KeyRotationReason.emergency),
    emergency: true,
  );

  Future<void> acknowledgePeerRotation(
    String rotationId, {
    required bool recoveryComparisonConfirmed,
  }) async {
    final generation = _beginMutation();
    if (generation == null) return;
    try {
      await _actions.acknowledgePeerRotation(
        rotationId,
        recoveryComparisonConfirmed: recoveryComparisonConfirmed,
      );
      if (!_currentMutation(generation)) return;
      await _refreshAfterAcknowledgement(generation);
    } on Object catch (error) {
      _failMutation(generation, error);
    }
  }

  Future<void> _refreshAfterAcknowledgement(int generation) async {
    try {
      final lifecycle = await _actions.synchronize();
      _applyMutation(generation, lifecycle);
    } on Object catch (error) {
      _failMutation(generation, error);
    }
  }

  Future<void> _runRead({
    required Future<DeviceKeyLifecycleState> Function() operation,
    bool loading = false,
  }) async {
    final generation = _beginRead(loading: loading);
    if (generation == null) return;
    try {
      _applyRead(generation, await operation());
    } on Object catch (error) {
      _failRead(generation, error);
    }
  }

  Future<void> _runMutation({
    required Future<DeviceKeyLifecycleState> Function() operation,
    bool emergency = false,
  }) async {
    final generation = _beginMutation(emergency: emergency);
    if (generation == null) return;
    try {
      _applyMutation(generation, await operation());
    } on Object catch (error) {
      _failMutation(generation, error);
    }
  }

  int? _beginRead({required bool loading}) {
    // A read cannot supersede an irreversible operation: it could otherwise
    // hide its busy state or invalidate its completion generation.
    if (_disposed || _mutationInFlight) return null;
    final generation = ++_generation;
    state = KeyLifecycleUiState(
      lifecycle: state.lifecycle,
      phase: loading ? KeyLifecycleUiPhase.loading : state.phase,
    );
    return generation;
  }

  int? _beginMutation({bool emergency = false}) {
    if (_disposed || _mutationInFlight) return null;
    _mutationInFlight = true;
    final generation = ++_generation;
    state = KeyLifecycleUiState(
      lifecycle: state.lifecycle,
      phase: emergency ? KeyLifecycleUiPhase.emergency : state.phase,
      isWorking: true,
    );
    return generation;
  }

  void _applyRead(int generation, DeviceKeyLifecycleState lifecycle) {
    if (!_currentRead(generation)) return;
    _applyState(lifecycle, isWorking: _mutationInFlight);
  }

  void _applyMutation(int generation, DeviceKeyLifecycleState lifecycle) {
    if (!_currentMutation(generation)) return;
    _mutationInFlight = false;
    _applyState(lifecycle);
  }

  void _applyState(
    DeviceKeyLifecycleState lifecycle, {
    bool isWorking = false,
  }) {
    state = KeyLifecycleUiState(
      lifecycle: lifecycle,
      phase: lifecycle.recoveryRequired
          ? KeyLifecycleUiPhase.recovery
          : lifecycle.pendingRotationId != null
          ? KeyLifecycleUiPhase.pending
          : KeyLifecycleUiPhase.ready,
      isWorking: isWorking,
    );
  }

  void _failRead(int generation, Object error) {
    if (!_currentRead(generation)) return;
    _failState(error, isWorking: _mutationInFlight);
  }

  void _failMutation(int generation, Object error) {
    if (!_currentMutation(generation)) return;
    _mutationInFlight = false;
    _failState(error);
  }

  void _failState(Object error, {bool isWorking = false}) {
    state = KeyLifecycleUiState(
      lifecycle: state.lifecycle,
      phase: KeyLifecycleUiPhase.failed,
      failure: KeyLifecycleUiFailure(_safeCode(error)),
      isWorking: isWorking,
    );
  }

  bool _currentRead(int generation) =>
      !_disposed && generation == _generation && !_mutationInFlight;

  bool _currentMutation(int generation) =>
      !_disposed && _mutationInFlight && generation == _generation;

  static String _safeCode(Object error) {
    const allowed = {
      'NETWORK_UNAVAILABLE',
      'KEY_CONTINUITY_INVALID',
      'KEY_RECOVERY_REQUIRED',
      'KEY_ROTATION_CONFLICT',
      'KEY_ROTATION_NOT_DUE',
      'KEY_VERSION_INVALID',
      'KEY_RESPONSE_INVALID',
    };
    if (error is KeyLifecycleException && allowed.contains(error.code)) {
      return error.code;
    }
    return 'KEY_LIFECYCLE_UNAVAILABLE';
  }

  @override
  void dispose() {
    _disposed = true;
    _mutationInFlight = false;
    _generation++;
    super.dispose();
  }
}
