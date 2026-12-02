import 'dart:async';

import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';

class AccountUiState {
  const AccountUiState({
    this.isWorking = false,
    this.failure,
    this.sessions = const [],
    this.devices = const [],
    this.auditEvents = const [],
    this.lastLogin,
    this.sessionNextCursor,
    this.auditNextCursor,
    this.sessionActiveOnly,
    this.selectedSession,
  });

  final bool isWorking;
  final AccountFailure? failure;
  final List<AccountSession> sessions;
  final List<AccountDevice> devices;
  final List<AccountAuditEvent> auditEvents;
  final AccountLastLogin? lastLogin;
  final String? sessionNextCursor;
  final String? auditNextCursor;
  final bool? sessionActiveOnly;
  final AccountSession? selectedSession;

  AccountUiState copyWith({
    bool? isWorking,
    AccountFailure? failure,
    List<AccountSession>? sessions,
    List<AccountDevice>? devices,
    List<AccountAuditEvent>? auditEvents,
    AccountLastLogin? lastLogin,
    String? sessionNextCursor,
    String? auditNextCursor,
    bool clearLastLogin = false,
    bool clearSessionNextCursor = false,
    bool clearAuditNextCursor = false,
    bool? sessionActiveOnly,
    AccountSession? selectedSession,
    bool clearSelectedSession = false,
    bool clearFailure = false,
  }) => AccountUiState(
    isWorking: isWorking ?? this.isWorking,
    failure: clearFailure ? null : failure ?? this.failure,
    sessions: sessions ?? this.sessions,
    devices: devices ?? this.devices,
    auditEvents: auditEvents ?? this.auditEvents,
    lastLogin: clearLastLogin ? null : lastLogin ?? this.lastLogin,
    sessionNextCursor: clearSessionNextCursor
        ? null
        : sessionNextCursor ?? this.sessionNextCursor,
    auditNextCursor: clearAuditNextCursor
        ? null
        : auditNextCursor ?? this.auditNextCursor,
    sessionActiveOnly: sessionActiveOnly ?? this.sessionActiveOnly,
    selectedSession: clearSelectedSession
        ? null
        : selectedSession ?? this.selectedSession,
  );
}

/// UI-only coordinator. It imports facade/domain exclusively, never base or
/// platform implementations, so widgets can use just ui_service and domain.
class AccountController {
  AccountController(this._facade);

  final AccountSessionFacade _facade;
  AccountUiState _state = const AccountUiState();
  final _stateChanges = StreamController<AccountUiState>.broadcast();

  AccountUiState get state => _state;
  set state(AccountUiState value) {
    _state = value;
    if (!_stateChanges.isClosed) _stateChanges.add(value);
  }

  Stream<AccountUiState> get stateChanges => _stateChanges.stream;
  int _generation = 0;
  int _sessionGeneration = 0;
  int _auditGeneration = 0;
  int _lastLoginGeneration = 0;
  int _detailGeneration = 0;
  bool _disposed = false;
  bool _registeredDevicesBlocked = false;
  Future<SignOutOutcome>? _confirmLogoutInFlight;
  int? _confirmLogoutGeneration;
  final StreamController<int> _accountTransitions =
      StreamController<int>.broadcast(sync: true);

  Stream<int> get accountTransitions => _accountTransitions.stream;
  int get accountGeneration => _generation;

  Future<AccountResult<LoginOutcome>> login(
    AccountCredentials credentials, {
    String? deviceId,
  }) async {
    if (_disposed) return _disposedFailure();
    final generation = _beginAccountTransition();
    state = const AccountUiState(isWorking: true);
    final result = await _facade.login(credentials, deviceId: deviceId);
    if (_isCurrent(generation)) {
      _registeredDevicesBlocked =
          result is! AccountSuccess<LoginOutcome> ||
          result.value is! AuthenticatedLogin;
      state = _withResult(result);
    }
    return result;
  }

  Future<AccountResult<LoginOutcome>> loginForRevokedDeviceEnrollment(
    AccountCredentials credentials,
  ) async {
    if (_disposed) return _disposedFailure();
    final generation = _beginAccountTransition();
    state = const AccountUiState(isWorking: true);
    final result = await _facade.loginForRevokedDeviceEnrollment(credentials);
    if (_isCurrent(generation)) {
      _registeredDevicesBlocked = true;
      state = _withResult(result);
    }
    return result;
  }

  /// Resolve only the authenticated device, never a different account device.
  Future<String?> authenticatedDeviceRole(String deviceId) async {
    final devices = await accountDevices();
    if (devices == null) return null;
    final matches = devices.where(
      (device) =>
          device.deviceId == deviceId &&
          device.status.toUpperCase() == 'ACTIVE',
    );
    if (matches.length != 1) return null;
    final role = matches.single.role.toUpperCase();
    return role == 'MAIN' || role == 'SOURCE' ? role : null;
  }

  Future<List<AccountDevice>?> accountDevices() async {
    if (_disposed) return null;
    final generation = _generation;
    final result = await _facade.listDevices();
    return _isCurrent(generation) &&
            result is AccountSuccess<List<AccountDevice>>
        ? result.value
        : null;
  }

  Future<List<RegisteredDeviceView>?> registeredDevices() async {
    if (_disposed || _registeredDevicesBlocked) return null;
    final generation = _generation;
    final result = await _facade.registeredDevices();
    if (!_isCurrent(generation) || _registeredDevicesBlocked) return null;
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
      return null;
    }
    return result is AccountSuccess<List<RegisteredDeviceView>>
        ? result.value
        : null;
  }

  Future<AccountResult<AccountRegistration>> register(
    AccountCredentials credentials,
  ) => _run(() => _facade.register(credentials));

  Future<AccountResult<void>> verifyEmail(String token) =>
      _runVoid(() => _facade.verifyEmail(token));

  Future<AccountResult<EmailVerificationStatus>> verificationStatus(
    AccountCredentials credentials,
  ) => _run(() => _facade.verificationStatus(credentials));

  Future<AccountResult<EmailVerificationResend>> resendVerification(
    AccountCredentials credentials,
  ) => _run(() => _facade.resendVerification(credentials));

  Future<AccountResult<String>> changeRegistrationEmail(
    AccountCredentials credentials,
    String newEmail,
  ) => _run(() => _facade.changeRegistrationEmail(credentials, newEmail));

  Future<AccountResult<AccountTokenSet>> enroll(
    DeviceEnrollmentRequest request,
  ) async {
    if (_disposed) return _disposedFailure();
    final generation = _beginAccountTransition();
    final result = await _run(() => _facade.enroll(request));
    if (_isCurrent(generation) && result is AccountSuccess<AccountTokenSet>) {
      _registeredDevicesBlocked = false;
    }
    return result;
  }

  Future<AccountResult<AccountTokenSet>> refresh() async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await _facade.refresh();
    if (_isCurrent(generation)) {
      if (_invalidatesAccount(result)) {
        _clearSensitiveState(_failureOf(result));
      } else {
        state = _withResult(result);
      }
    }
    return result;
  }

  Future<AccountResult<void>> logout() async {
    if (_disposed) return _disposedFailure();
    final generation = _beginAccountTransition();
    state = const AccountUiState(isWorking: true);
    final result = await _facade.logout();
    if (_isCurrent(generation)) state = const AccountUiState();
    return result;
  }

  Future<SignOutOutcome> confirmLogout() {
    if (_disposed) return Future.value(SignOutOutcome.superseded);
    if (_confirmLogoutInFlight != null &&
        _confirmLogoutGeneration == _generation) {
      return _confirmLogoutInFlight!;
    }
    final generation = _beginAccountTransition();
    state = const AccountUiState(isWorking: true);
    _confirmLogoutGeneration = generation;
    final future = _confirmLogout(generation);
    _confirmLogoutInFlight = future;
    future.whenComplete(() {
      if (identical(_confirmLogoutInFlight, future)) {
        _confirmLogoutInFlight = null;
        _confirmLogoutGeneration = null;
      }
    });
    return future;
  }

  Future<SignOutOutcome> _confirmLogout(int generation) async {
    final result = await _facade.confirmLogout();
    if (!_isCurrent(generation)) return SignOutOutcome.superseded;
    state = const AccountUiState();
    return result;
  }

  Future<AccountResult<void>> revokeSession(String sessionId) =>
      _runVoid(() => _facade.revokeSession(sessionId));

  Future<AccountResult<AccountPage<AccountSession>>> loadSessionHistory({
    bool activeOnly = false,
    bool append = false,
  }) async {
    if (_disposed) return _disposedFailure();
    if (append && state.sessionActiveOnly != activeOnly) append = false;
    if (append && state.sessionNextCursor == null) {
      return AccountSuccess(
        AccountPage(items: state.sessions, nextCursor: null),
      );
    }
    final generation = _generation;
    final requestGeneration = ++_sessionGeneration;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await _facade.sessionHistory(
      activeOnly: activeOnly,
      before: append ? state.sessionNextCursor : null,
    );
    if (!_isCurrent(generation) || requestGeneration != _sessionGeneration) {
      return result;
    }
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
      return result;
    }
    state = switch (result) {
      AccountSuccess<AccountPage<AccountSession>>(value: final page) =>
        state.copyWith(
          isWorking: false,
          sessions: append ? [...state.sessions, ...page.items] : page.items,
          sessionNextCursor: page.nextCursor,
          clearSessionNextCursor: page.nextCursor == null,
          sessionActiveOnly: activeOnly,
          clearSelectedSession: !append,
          clearFailure: true,
        ),
      AccountFailureResult<AccountPage<AccountSession>>(
        failure: final failure,
      ) =>
        state.copyWith(isWorking: false, failure: failure),
    };
    return result;
  }

  Future<AccountResult<AccountPage<AccountAuditEvent>>> loadSecurityAudit({
    bool append = false,
  }) async {
    if (_disposed) return _disposedFailure();
    if (append && state.auditNextCursor == null) {
      return AccountSuccess(
        AccountPage(items: state.auditEvents, nextCursor: null),
      );
    }
    final generation = _generation;
    final requestGeneration = ++_auditGeneration;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final before = append ? int.tryParse(state.auditNextCursor ?? '') : null;
    final result = await _facade.securityAudit(before: before);
    if (!_isCurrent(generation) || requestGeneration != _auditGeneration) {
      return result;
    }
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
      return result;
    }
    state = switch (result) {
      AccountSuccess<AccountPage<AccountAuditEvent>>(value: final page) =>
        state.copyWith(
          isWorking: false,
          auditEvents: append
              ? [...state.auditEvents, ...page.items]
              : page.items,
          auditNextCursor: page.nextCursor,
          clearAuditNextCursor: page.nextCursor == null,
          clearFailure: true,
        ),
      AccountFailureResult<AccountPage<AccountAuditEvent>>(
        failure: final failure,
      ) =>
        state.copyWith(isWorking: false, failure: failure),
    };
    return result;
  }

  Future<AccountResult<AccountLastLogin>> loadLastLogin() async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    final requestGeneration = ++_lastLoginGeneration;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await _facade.lastLogin();
    if (!_isCurrent(generation) || requestGeneration != _lastLoginGeneration) {
      return result;
    }
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
      return result;
    }
    state = switch (result) {
      AccountSuccess<AccountLastLogin>(value: final value) => state.copyWith(
        isWorking: false,
        lastLogin: value,
        clearFailure: true,
      ),
      AccountFailureResult<AccountLastLogin>(failure: final failure) =>
        state.copyWith(isWorking: false, failure: failure),
    };
    return result;
  }

  Future<AccountResult<AccountSession>> loadSessionDetail(
    String sessionId,
  ) async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    final requestGeneration = ++_detailGeneration;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await _facade.sessionDetail(sessionId);
    if (!_isCurrent(generation) || requestGeneration != _detailGeneration) {
      return result;
    }
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
      return result;
    }
    state = switch (result) {
      AccountSuccess<AccountSession>(value: final session) => state.copyWith(
        isWorking: false,
        selectedSession: session,
        clearFailure: true,
      ),
      AccountFailureResult<AccountSession>(failure: final failure) =>
        state.copyWith(isWorking: false, failure: failure),
    };
    return result;
  }

  Future<AccountResult<void>> updateOwnFcmToken(String? token) =>
      _runVoid(() => _facade.updateOwnFcmToken(token));

  Future<AccountResult<void>> revokeDevice(String deviceId) async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    final bool isOwnDevice;
    try {
      isOwnDevice = await _facade.isCurrentDevice(deviceId);
    } catch (_) {
      const failure = AccountFailure(AccountFailureCode.network);
      if (_isCurrent(generation)) {
        state = state.copyWith(isWorking: false, failure: failure);
      }
      return const AccountFailureResult(failure);
    }
    if (!_isCurrent(generation)) return _disposedFailure();
    final result = await _runVoid(() => _facade.revokeDevice(deviceId));
    if (isOwnDevice &&
        result is AccountSuccess<void> &&
        _isCurrent(generation)) {
      _clearSensitiveState();
    }
    return result;
  }

  Future<void> loadSessionsAndDevices() async {
    if (_disposed) return;
    final generation = _generation;
    final sessionGeneration = ++_sessionGeneration;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final sessions = await _facade.listSessions();
    final devices = await _facade.listDevices();
    final failure = _failureOf(sessions) ?? _failureOf(devices);
    if (!_isCurrent(generation) || sessionGeneration != _sessionGeneration) {
      return;
    }
    if (_invalidatesAccount(sessions) || _invalidatesAccount(devices)) {
      _clearSensitiveState(failure);
      return;
    }
    state = state.copyWith(
      isWorking: false,
      failure: failure,
      sessions: sessions is AccountSuccess<List<AccountSession>>
          ? sessions.value
          : null,
      devices: devices is AccountSuccess<List<AccountDevice>>
          ? devices.value
          : null,
    );
  }

  Future<AccountResult<void>> requestPasswordReset(String email) =>
      _runVoid(() => _facade.requestPasswordReset(email));

  Future<AccountResult<void>> resetPassword({
    required String token,
    required String password,
  }) => _runVoid(() => _facade.resetPassword(token: token, password: password));

  Future<AccountResult<void>> _runVoid(
    Future<AccountResult<void>> Function() action,
  ) async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await action();
    if (!_isCurrent(generation)) return result;
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
    } else {
      state = _withResult(result);
    }
    return result;
  }

  Future<AccountResult<T>> _run<T>(
    Future<AccountResult<T>> Function() action,
  ) async {
    if (_disposed) return _disposedFailure();
    final generation = _generation;
    state = state.copyWith(isWorking: true, clearFailure: true);
    final result = await action();
    if (!_isCurrent(generation)) return result;
    if (_invalidatesAccount(result)) {
      _clearSensitiveState(_failureOf(result));
    } else {
      state = _withResult(result);
    }
    return result;
  }

  AccountUiState _withResult<T>(AccountResult<T> result) {
    final failure = _failureOf(result);
    return state.copyWith(
      isWorking: false,
      failure: failure,
      clearFailure: failure == null,
    );
  }

  AccountFailure? _failureOf<T>(AccountResult<T> result) => switch (result) {
    AccountFailureResult<T>(failure: final failure) => failure,
    AccountSuccess<T>() => null,
  };

  int _beginAccountTransition() {
    _registeredDevicesBlocked = true;
    final generation = ++_generation;
    _accountTransitions.add(generation);
    return generation;
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  bool _invalidatesAccount<T>(AccountResult<T> result) =>
      _failureOf(result)?.code == AccountFailureCode.sessionExpired ||
      _failureOf(result)?.code == AccountFailureCode.deviceRevoked;

  void _clearSensitiveState([AccountFailure? failure]) {
    _beginAccountTransition();
    _sessionGeneration++;
    _auditGeneration++;
    _lastLoginGeneration++;
    _detailGeneration++;
    state = AccountUiState(failure: failure);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _beginAccountTransition();
    _sessionGeneration++;
    _auditGeneration++;
    _lastLoginGeneration++;
    _detailGeneration++;
    _accountTransitions.close();
    _stateChanges.close();
  }

  AccountFailureResult<T> _disposedFailure<T>() => const AccountFailureResult(
    AccountFailure(AccountFailureCode.sessionExpired),
  );
}
