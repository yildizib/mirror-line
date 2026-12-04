import 'package:mirrorline/features/account/ui_service/source_self_unpair_controller.dart';
import 'package:mirrorline/features/pairing/ui/source_self_unpair_route.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/app/main_source_devices_route.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart'
    show KeyLifecycleRoute, MainPairingRoute;
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/account_action_screen.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/device_enrollment_facade.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_gateway.dart';
import 'package:mirrorline/features/pairing/base/server_pairing_proof_signer.dart';
import 'package:mirrorline/features/pairing/facade/server_pairing_facade.dart';
import 'package:mirrorline/features/pairing/facade/source_enrollment_pairing_composition_provider.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/canonical_json.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/features/notifications/ui/notification_group_detail_screen.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/features/home/ui/source_privacy_overview_screen.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/permissions/facade/permission_status_facade.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/sync/facade/relay_test_facade.dart';
import 'package:mirrorline/features/sync/ui/relay_test_route.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/features/settings/ui/reliability_settings_route.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/facade/local_history_facade.dart';
import 'package:mirrorline/features/settings/ui/passive_diagnostics_route.dart';
import 'package:mirrorline/features/settings/facade/release_information_facade.dart';
import 'package:mirrorline/features/settings/ui/release_information_route.dart';
import 'package:mirrorline/features/settings/ui_service/release_information_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MainPermissionGateway implements PermissionStatusGateway {
  PermissionState state = PermissionState.denied;
  PermissionState requestedState = PermissionState.granted;
  bool settingsResult = true;
  int requests = 0;
  int settingsOpens = 0;
  final checkedKinds = <PermissionKind>[];

  @override
  Future<PermissionState> status(PermissionKind kind) async {
    checkedKinds.add(kind);
    return state;
  }

  @override
  Future<void> requestSourceNotifications() async {}

  @override
  Future<void> requestContacts() async {}

  @override
  Future<void> requestCalls() async {}

  @override
  Future<void> requestSms() async {}

  @override
  Future<void> requestNotifications() async {
    requests++;
    state = requestedState;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpens++;
    return settingsResult;
  }

  @override
  Future<bool> openNotificationAccessSettings() async => false;
}

class _SourcePermissionGateway implements PermissionStatusGateway {
  final states = <PermissionKind, PermissionState>{
    for (final kind in PermissionKind.values) kind: PermissionState.denied,
  };
  PermissionState callResult = PermissionState.denied;
  PermissionState smsResult = PermissionState.denied;
  int calls = 0;
  int sms = 0;
  bool throwRequests = false;
  int notificationSettings = 0;
  int serviceRequests = 0;
  int contactRequests = 0;
  PermissionState serviceResult = PermissionState.denied;
  PermissionState contactResult = PermissionState.denied;
  bool settingsResult = true;
  final checked = <PermissionKind>[];
  @override
  Future<PermissionState> status(PermissionKind kind) async {
    checked.add(kind);
    return states[kind]!;
  }

  @override
  Future<void> requestCalls() async {
    calls++;
    if (throwRequests) throw StateError('request failed');
    states[PermissionKind.calls] = callResult;
  }

  @override
  Future<void> requestSms() async {
    sms++;
    if (throwRequests) throw StateError('request failed');
    states[PermissionKind.sms] = smsResult;
  }

  @override
  Future<void> requestSourceNotifications() async {
    serviceRequests++;
    if (throwRequests) throw StateError('request failed');
    states[PermissionKind.notifications] = serviceResult;
  }

  @override
  Future<void> requestContacts() async {
    contactRequests++;
    if (throwRequests) throw StateError('request failed');
    states[PermissionKind.contacts] = contactResult;
  }

  @override
  Future<void> requestNotifications() async =>
      throw StateError('Unexpected notification request');
  @override
  Future<bool> openSettings() async => settingsResult;
  @override
  Future<bool> openNotificationAccessSettings() async {
    notificationSettings++;
    return settingsResult;
  }
}

class _SourceSettings implements SettingsController {
  int batteryRequests = 0;
  int autoStartRequests = 0;
  SettingsActionResult batteryResult = SettingsActionResult.failed;
  SettingsActionResult autoStartResult = SettingsActionResult.failed;
  @override
  Future<SettingsActionResult> requestIgnoreBatteryOptimizations() async {
    batteryRequests++;
    return batteryResult;
  }

  @override
  Future<SettingsActionResult> openAppInfoSettings() async {
    batteryRequests++;
    return batteryResult;
  }

  @override
  Future<SettingsActionResult> openAutoStartSettings() async {
    autoStartRequests++;
    return autoStartResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SourceHistory implements LocalHistoryFacade {
  int count = 4;
  int clears = 0;
  int reads = 0;
  bool failRead = false;

  @override
  Future<int> days() async {
    reads++;
    if (failRead) throw StateError('read failed');
    return 30;
  }

  @override
  Future<int> recordCount() async => count;
  @override
  Future<void> clear() async {
    clears++;
    count = 0;
  }

  @override
  Future<void> selectDays(int value) async {}
  @override
  Future<void> sweep() async {}
  @override
  Future<void> resetForDevice() async {}
}

class _RelayFacadeStub implements RelayTestFacade {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ReleaseInformation implements ReleaseInformationFacade {
  int reads = 0;
  final checks = <String>[];

  @override
  Future<String?> readInstalledVersion() async {
    reads++;
    return '1.2.3+45';
  }

  @override
  Future<ReleaseCheckResult> check(String installedVersion) async {
    checks.add(installedVersion);
    return const ReleaseCheckResult(
      ReleaseRelation.current,
      latestVersion: '1.2.3',
    );
  }

  @override
  Future<bool> openRelease(String stableVersion) async =>
      throw StateError('Unexpected release opening');
}

class _SignOutFailure implements AuthenticatedSessionController {
  @override
  Future<SignOutOutcome> confirmLogout() async =>
      SignOutOutcome.localClearFailed;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RelaySpy extends RelayTestController {
  _RelaySpy(this.label) : super(_RelayFacadeStub());
  final String label;
  String? _selected;
  bool _consent = false;
  int sent = 0;
  int checked = 0;
  int withdrawals = 0;
  bool disposed = false;

  @override
  List<RelayTestPeer> get peers => [RelayTestPeer('private-peer-id', label)];
  @override
  String? get selectedPeerId => _selected;
  @override
  bool get consent => _consent;
  @override
  Future<void> selectPeer(String? value) async {
    _selected = value;
    _consent = false;
    notifyListeners();
  }

  @override
  void setConsent(bool value) {
    if (_consent && !value) withdrawals++;
    _consent = value;
    notifyListeners();
  }

  @override
  Future<void> sendTest() async => sent++;
  @override
  Future<void> checkNow() async => checked++;
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _Store implements AccountTokenStore {
  AccountTokenSet? value;
  var clearCount = 0;

  @override
  Future<void> clear() async {
    clearCount++;
    value = null;
  }

  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet value) async => this.value = value;
}

class _UnpairSession extends AccountSessionFacade {
  _UnpairSession(AccountApiGateway gateway, AccountTokenStore store)
    : super(gateway: gateway, tokenStore: store);
  int removals = 0;
  @override
  Future<SourceSelfUnpairOutcome> removeCurrentSource(
    String password,
    String key,
  ) async {
    removals++;
    await tokenStore.clear();
    return SourceSelfUnpairOutcome.success;
  }
}

class _RevokedSession extends AccountSessionFacade {
  _RevokedSession(AccountApiGateway gateway, AccountTokenStore store)
    : super(gateway: gateway, tokenStore: store);
  AccountFailureCode failure = AccountFailureCode.network;
  int recoveries = 0;
  @override
  Future<AccountResult<LoginOutcome>> login(
    AccountCredentials credentials, {
    String? deviceId,
  }) async => AccountFailureResult(AccountFailure(failure));
  @override
  Future<AccountResult<LoginOutcome>> loginForRevokedDeviceEnrollment(
    AccountCredentials credentials,
  ) async {
    recoveries++;
    return const AccountSuccess(
      EnrollmentRequiredLogin(
        DeviceEnrollmentChallenge(enrollmentToken: 't', challenge: 'c'),
      ),
    );
  }
}

class _LoginFailureGateway extends _Gateway {
  _LoginFailureGateway(this.code) : super(const {});
  final String code;
  final pending = Completer<Map<String, Object?>>();
  int calls = 0;
  String? verifiedToken;

  @override
  Future<Map<String, Object?>> changeRegistrationEmail(
    Map<String, Object?> request,
  ) async => {'sent': true, 'retryAfterSeconds': 60};

  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) {
    calls++;
    return pending.future;
  }

  @override
  Future<Map<String, Object?>> verificationStatus(
    Map<String, Object?> request,
  ) async => {'verified': false, 'expired': true, 'retryAfterSeconds': 0};

  void fail() =>
      pending.completeError(AccountApiException(code, statusCode: 403));

  @override
  Future<void> verifyEmail(String token) async {
    verifiedToken = token;
  }
}

class _Gateway implements AccountApiGateway {
  _Gateway(
    this.response, {
    this.sessionsResponse = const [],
    this.enrollResponse = const {},
    this.enrollFails = false,
    this.devicesResponse = const [
      {
        'deviceId': 'd',
        'role': 'MAIN',
        'status': 'ACTIVE',
        'displayName': 'Main phone',
        'createdAt': '2026-01-01T00:00:00Z',
      },
    ],
  });
  final Map<String, Object?> response;
  final List<Map<String, Object?>> sessionsResponse;
  final Map<String, Object?> enrollResponse;
  final bool enrollFails;
  final List<Map<String, Object?>> devicesResponse;
  var sessionRequests = 0;
  var logoutRequests = 0;
  Map<String, Object?>? enrollRequest;

  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async =>
      response;

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async =>
      devicesResponse;

  @override
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) async {
    sessionRequests++;
    return sessionsResponse;
  }

  @override
  Future<void> logout(String accessToken) async {
    logoutRequests++;
  }

  @override
  Future<Map<String, Object?>> enroll(Map<String, Object?> request) async {
    enrollRequest = request;
    if (enrollFails) throw const AccountApiException('AUTH_FORBIDDEN');
    return enrollResponse;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _VerificationGateway extends _Gateway {
  _VerificationGateway() : super(const {});
  final requests = <Map<String, Object?>>[];
  bool verified = false;
  bool expired = true;
  int cooldown = 0;
  int statusFailures = 0;
  int resendFailures = 0;
  String? changeFailure;
  Completer<Map<String, Object?>>? changePending;
  String? verifiedToken;

  @override
  Future<Map<String, Object?>> changeRegistrationEmail(
    Map<String, Object?> request,
  ) async {
    requests.add(request);
    if (changeFailure case final code?) throw AccountApiException(code);
    if (changePending case final pending?) return pending.future;
    return {'sent': true, 'retryAfterSeconds': 0};
  }

  @override
  Future<void> verifyEmail(String token) async {
    verifiedToken = token;
  }

  @override
  Future<Map<String, Object?>> register(Map<String, Object?> request) async {
    requests.add(request);
    return {'userId': 'new-user'};
  }

  @override
  Future<Map<String, Object?>> verificationStatus(
    Map<String, Object?> request,
  ) async {
    requests.add(request);
    if (statusFailures > 0) {
      statusFailures--;
      throw const AccountApiException('UNAVAILABLE');
    }
    return {
      'verified': verified,
      'expired': !verified && expired,
      'retryAfterSeconds': cooldown,
    };
  }

  @override
  Future<Map<String, Object?>> resendVerification(
    Map<String, Object?> request,
  ) async {
    requests.add(request);
    if (resendFailures > 0) {
      resendFailures--;
      throw const AccountApiException('UNAVAILABLE');
    }
    return {'sent': true, 'retryAfterSeconds': 60};
  }
}

class _KeyStore implements SecureKeyValueStore {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _DelayedFailingVault extends DeviceKeyVault {
  _DelayedFailingVault(this.started, this.release)
    : super(userId: 'user', deviceId: 'device', storage: _KeyStore());

  final Completer<void> started;
  final Completer<void> release;

  @override
  Future<void> installRegisteredKeys({
    required SimpleKeyPair signing,
    required SimpleKeyPair encryption,
    required DateTime activatedAt,
  }) async {
    started.complete();
    await release.future;
    throw StateError('storage unavailable');
  }
}

class _RecoveredPairingFacade implements ServerPairingFacade {
  _RecoveredPairingFacade(this.recoveredTransactions);
  @override
  final List<ServerPairingTransaction> recoveredTransactions;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PairingGateway implements ServerPairingGateway {
  Completer<Map<String, Object?>>? pendingEligibility;
  int createCalls = 0;
  int current = 0;
  bool createSucceeds = false;

  @override
  Future<Map<String, Object?>> eligibility(String accessToken) async {
    final pending = pendingEligibility;
    if (pending != null) return pending.future;
    return {
      'capacity': {'current': current, 'max': 5},
      'eligible': current < 5,
    };
  }

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async => [];

  @override
  Future<Map<String, Object?>> create(
    String accessToken,
    String idempotencyKey,
  ) async {
    createCalls++;
    if (createSucceeds) {
      return {
        'pairingId': '00000000-0000-4000-8000-000000000013',
        'localRole': 'MAIN',
        'state': 'created',
        'protocolVersion': 1,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
        'capacity': {'current': current, 'max': 5},
        'code': 'ABCDEFGHJK',
        'transcript': null,
        'comparisonValue': null,
      };
    }
    throw const ServerPairingApiException('NETWORK');
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PairingSigner implements ServerPairingProofSigner {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailOnceSourceActivator implements SourceRoleActivator {
  int calls = 0;
  final first = Completer<SourceRoleActivationResult>();
  final second = Completer<SourceRoleActivationResult>();
  @override
  Future<SourceRoleActivationResult> activate() async {
    calls++;
    return calls == 1 ? first.future : second.future;
  }
}

class _SuccessfulSourceActivator implements SourceRoleActivator {
  int calls = 0;
  @override
  Future<SourceRoleActivationResult> activate() async {
    calls++;
    return SourceRoleActivationResult.activated;
  }
}

class _LifecycleActions implements KeyLifecycleActions {
  const _LifecycleActions();

  DeviceKeyLifecycleState get _state => const DeviceKeyLifecycleState(
    activeKeyVersion: 10,
    keys: [],
    recoveryRequired: false,
  );

  @override
  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  }) async {}

  @override
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) async =>
      _state;

  @override
  Future<DeviceKeyLifecycleState> rotateIfDue() async => _state;

  @override
  Future<DeviceKeyLifecycleState> state() async => _state;

  @override
  Future<DeviceKeyLifecycleState> synchronize() async => _state;
}

class _SourceLifecycleActions implements KeyLifecycleActions {
  DeviceKeyLifecycleState value = const DeviceKeyLifecycleState(
    activeKeyVersion: 10,
    keys: [],
    recoveryRequired: false,
  );
  Completer<DeviceKeyLifecycleState>? pendingLoad;
  Object? loadError;
  int reads = 0;
  int refreshes = 0;

  @override
  Future<DeviceKeyLifecycleState> state() async {
    reads++;
    final error = loadError;
    if (error != null) throw error;
    return pendingLoad == null ? value : pendingLoad!.future;
  }

  @override
  Future<DeviceKeyLifecycleState> synchronize() async {
    refreshes++;
    return value;
  }

  @override
  Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason) async =>
      value;

  @override
  Future<DeviceKeyLifecycleState> rotateIfDue() async => value;

  @override
  Future<void> acknowledgePeerRotation(
    String rotationId, {
    bool recoveryComparisonConfirmed = false,
  }) async {}
}

void main() {
  Future<void> openSignIn(WidgetTester tester) async {
    final welcome = find.byType(WelcomeScreen);
    expect(welcome, findsOneWidget);
    final l10n = AppLocalizations.of(tester.element(welcome));
    final signIn = find.widgetWithText(FilledButton, l10n.authSignIn);
    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  }

  Future<void> show(
    WidgetTester tester,
    Map<String, Object?> response, {
    _Gateway? gateway,
    _Store? store,
    AccountSessionFacade? sessionFacade,
    KeyLifecycleController? lifecycleController,
    Future<KeyLifecycleController?> Function(Ref ref)? lifecycleFactory,
    DeviceEnrollmentFacade? enrollmentFacade,
    _MainPermissionGateway? mainPermissions,
    _SourcePermissionGateway? sourcePermissions,
    _SourceSettings? sourceSettings,
    Future<ReliabilityStatus> Function()? loadReliability,
    PairingFlowPresenter? sourcePairingPresenter,
    PairingFlowPresenter? mainPairingPresenter,
    Future<ServerPairingFacade?> Function()? pairingComposition,
    SourceRoleActivator? sourceRoleActivator,
    Future<Map<SourcePermission, PermissionState>> Function()? loadPermissions,
    _RelaySpy Function()? relayFactory,
    AuthenticatedSessionController? authenticatedSession,
    ReleaseInformationFacade? releaseInformation,
    LocalHistoryFacade? history,
    Locale locale = const Locale('en'),
    bool useLocaleProvider = false,
    Future<String?> Function()? loadMainName,
    double textScale = 1,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        reliabilityStatusProvider.overrideWith(
          (ref) =>
              loadReliability?.call() ??
              Future.value(
                const ReliabilityStatus(
                  battery: PermissionState.unknown,
                  autoStartAvailable: false,
                  androidSupported: true,
                ),
              ),
        ),
        if (loadMainName != null)
          sourceMainNameProvider.overrideWith((ref) => loadMainName()),
        if (history != null)
          localHistoryFacadeProvider.overrideWithValue(history),
        if (releaseInformation != null)
          releaseInformationFacadeProvider.overrideWithValue(
            releaseInformation,
          ),
        if (authenticatedSession != null)
          authenticatedSessionControllerProvider.overrideWithValue(
            authenticatedSession,
          ),
        if (relayFactory != null)
          relayTestControllerProvider.overrideWith((ref) async {
            final controller = relayFactory();
            ref.onDispose(controller.dispose);
            return controller;
          }),
        accountSessionFacadeProvider.overrideWithValue(
          sessionFacade ??
              AccountSessionFacade(
                gateway: gateway ?? _Gateway(response),
                tokenStore: store ?? _Store(),
              ),
        ),
        if (lifecycleFactory != null)
          keyLifecycleControllerProvider.overrideWith(lifecycleFactory)
        else if (lifecycleController != null)
          keyLifecycleControllerProvider.overrideWith(
            (_) async => lifecycleController,
          ),
        if (sourceSettings != null)
          settingsControllerProvider.overrideWithValue(sourceSettings),
        if (sourcePermissions != null)
          permissionStatusFacadeProvider.overrideWithValue(
            PermissionStatusFacade(sourcePermissions),
          ),
        if (mainPermissions != null)
          permissionStatusFacadeProvider.overrideWithValue(
            PermissionStatusFacade(mainPermissions),
          ),
        if (enrollmentFacade != null)
          deviceEnrollmentFacadeProvider.overrideWithValue(enrollmentFacade),
        if (sourcePairingPresenter != null)
          sourceEnrollmentPairingPresenterProvider.overrideWith(
            (_) async => sourcePairingPresenter,
          ),
        if (mainPairingPresenter != null)
          mainPairingPresenterProvider.overrideWith(
            (_) async => mainPairingPresenter,
          ),
        if (pairingComposition != null)
          sourceEnrollmentPairingFacadeProvider.overrideWith(
            (_) => pairingComposition(),
          ),
        if (sourceRoleActivator != null)
          sourceRoleActivationControllerProvider.overrideWithValue(
            sourceRoleActivator,
          ),
        sourcePermissionStatusProvider.overrideWith(
          (ref) =>
              loadPermissions?.call() ??
              Future.value({
                SourcePermission.calls: PermissionState.denied,
                SourcePermission.sms: PermissionState.granted,
                SourcePermission.service: PermissionState.denied,
                SourcePermission.contacts: PermissionState.granted,
              }),
        ),
        if (sourcePermissions == null)
          permissionStatusProvider.overrideWith(
            (ref, isMain) async => {
              PermissionKind.notifications: PermissionState.denied,
              if (!isMain) PermissionKind.calls: PermissionState.granted,
            },
          ),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          locale: useLocaleProvider
              ? ref.watch(localeProvider) ?? locale
              : locale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          theme: buildMirrorLineTheme(Brightness.light),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const PrimaryAppShell(),
        ),
      ),
    ),
  );

  Future<AppLocalizations> openVerificationFromRegistration(
    WidgetTester tester,
    _VerificationGateway gateway,
    Locale locale,
  ) async {
    await show(tester, const {}, gateway: gateway, locale: locale);
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(WelcomeScreen)));
    await tester.tap(find.widgetWithText(OutlinedButton, l.authCreateAccount));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'person@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'Password123!');
    await tester.enterText(find.byType(TextField).at(2), 'Password123!');
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    final submit = find.widgetWithText(FilledButton, l.authCreateAccount);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return l;
  }

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('change registration email route ${locale.languageCode}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final gateway = _VerificationGateway();
      final l = await openVerificationFromRegistration(tester, gateway, locale);
      await tester.ensureVisible(find.text(l.verifyChangeEmail));
      await tester.tap(find.text(l.verifyChangeEmail));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(l.verifyBody('person@example.com')), findsOneWidget);
      await tester.tap(find.text(l.verifyChangeEmail));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'new@example.com');
      gateway.changeFailure = 'EMAIL_ALREADY_IN_USE';
      final save = find.text(locale.languageCode == 'tr' ? 'Kaydet' : 'Save');
      await tester.tap(save);
      await tester.pump();
      expect(find.text('new@example.com'), findsOneWidget);
      expect(
        find.text(
          locale.languageCode == 'tr'
              ? 'Bu e-postayla oluşturulmuş bir hesap var.'
              : 'An account already exists for this email.',
        ),
        findsOneWidget,
      );
      for (final failure in [
        (
          'VALIDATION_FAILED',
          'Geçerli bir e-posta adresi gir.',
          'Enter a valid email address.',
        ),
        (
          'NETWORK_ERROR',
          'Bağlantını kontrol edip tekrar dene.',
          'Check your connection and try again.',
        ),
        (
          'UNAVAILABLE',
          'Bir sorun oluştu. Tekrar dene.',
          'Something went wrong. Try again.',
        ),
      ]) {
        gateway.changeFailure = failure.$1;
        await tester.tap(save);
        await tester.pump();
        expect(
          find.text(locale.languageCode == 'tr' ? failure.$2 : failure.$3),
          findsOneWidget,
        );
        expect(find.text('new@example.com'), findsOneWidget);
      }
      gateway.changeFailure = null;
      gateway.changePending = Completer<Map<String, Object?>>();
      await tester.tap(save);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      gateway.changePending!.complete({'sent': true, 'retryAfterSeconds': 0});
      await tester.pumpAndSettle();
      expect(find.text(l.verifyBody('new@example.com')), findsOneWidget);
      expect(gateway.requests.last, {
        'email': 'new@example.com',
        'password': 'Password123!',
      });
      expect(find.text(l.accountActionCode), findsOneWidget);
    });
    testWidgets(
      'verification pending cooldown and retry ${locale.languageCode}',
      (tester) async {
        final gateway = _VerificationGateway()
          ..expired = false
          ..cooldown = 19
          ..statusFailures = 1
          ..resendFailures = 1;
        final l = await openVerificationFromRegistration(
          tester,
          gateway,
          locale,
        );
        expect(find.text(l.verifyCheckFailed), findsOneWidget);
        await tester.tap(find.text(l.verifyCheckAgain));
        await tester.pump();
        expect(find.text(l.verifyCheckFailed), findsNothing);
        expect(find.text(l.verifyExpired), findsNothing);
        expect(find.text(l.verifyCooldown(19)), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, l.verifyResend),
              )
              .onPressed,
          isNull,
        );
        gateway.cooldown = 0;
        await tester.tap(find.text(l.verifyCheckAgain));
        await tester.pump();
        await tester.tap(find.text(l.verifyResend));
        await tester.pump();
        expect(find.text(l.verifyResendFailed), findsOneWidget);
        await tester.tap(find.text(l.verifyResend));
        await tester.pump();
        expect(find.text(l.verifySent), findsOneWidget);
        expect(gateway.requests.last, {
          'email': 'person@example.com',
          'password': 'Password123!',
        });
      },
    );

    testWidgets(
      'verification manual code and cancellation ${locale.languageCode}',
      (tester) async {
        final gateway = _VerificationGateway();
        final l = await openVerificationFromRegistration(
          tester,
          gateway,
          locale,
        );
        await tester.ensureVisible(find.text(l.accountActionCode));
        await tester.tap(find.text(l.accountActionCode));
        await tester.pumpAndSettle();
        expect(find.byType(AccountActionScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(VerifyEmailScreen), findsOneWidget);
        await tester.tap(find.text(l.accountActionCode));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'verification-code');
        await tester.tap(
          find.widgetWithText(FilledButton, l.accountActionConfirmVerify),
        );
        await tester.pumpAndSettle();
        expect(gateway.verifiedToken, 'verification-code');
        await tester.tap(find.widgetWithText(FilledButton, l.accountActionOk));
        await tester.pumpAndSettle();
        expect(find.text(l.verifySuccess), findsOneWidget);
      },
    );
  }

  testWidgets('registration opens verification and remains signed out', (
    tester,
  ) async {
    final gateway = _VerificationGateway();
    final store = _Store();
    await show(tester, const {}, gateway: gateway, store: store);
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(WelcomeScreen)),
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, l10n.authCreateAccount),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'person@example.com');
    await tester.enterText(fields.at(1), 'Password123!');
    await tester.enterText(fields.at(2), 'Password123!');
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    final submit = find.widgetWithText(FilledButton, l10n.authCreateAccount);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.text(l10n.verifyBody('person@example.com')), findsOneWidget);
    expect(find.text(l10n.verifyExpired), findsOneWidget);
    expect(find.text(l10n.verifyChangeEmail), findsOneWidget);
    expect(gateway.requests.last, {
      'email': 'person@example.com',
      'password': 'Password123!',
    });
    await tester.tap(find.text(l10n.verifyResend));
    await tester.pump();
    expect(find.text(l10n.verifySent), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, l10n.verifyResend),
          )
          .onPressed,
      isNull,
    );
    gateway.verified = true;
    await tester.tap(find.text(l10n.verifyCheckAgain));
    await tester.pump();
    expect(find.text(l10n.verifySuccess), findsOneWidget);
    expect(store.value, isNull);
    await tester.tap(find.text(l10n.authSignIn));
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsNothing);
    expect(store.value, isNull);
  });

  DeviceEnrollmentChallenge challenge() => const DeviceEnrollmentChallenge(
    enrollmentToken: 'enrollment-token',
    challenge: 'Y2hhbGxlbmdl',
  );

  PairingFlowPresenter presenter({
    required bool main,
    ServerPairingUiState state = const ServerPairingUiState(),
  }) {
    final role = main ? ServerPairingRole.main : ServerPairingRole.source;
    final recovered = state.transaction;
    final controller = recovered?.state == ServerPairingState.completed
        ? ServerPairingController(
            _RecoveredPairingFacade([recovered!]),
            resumeRole: role,
          )
        : (ServerPairingController(
            ServerPairingFacade(
              gateway: _PairingGateway(),
              tokenStore: _Store(),
              signer: _PairingSigner(),
            ),
          )..state = state);
    return PairingFlowPresenter(isMain: main, controller: controller);
  }

  ServerPairingUiState completed(ServerPairingRole role) =>
      ServerPairingUiState(
        transaction: ServerPairingTransaction(
          pairingId: '00000000-0000-4000-8000-000000000001',
          state: ServerPairingState.completed,
          localRole: role,
          expiresAt: DateTime.now().add(const Duration(minutes: 5)),
          capacity: const PairingCapacity(current: 1, maximum: 5),
        ),
      );

  Future<void> loginForRelay(WidgetTester tester) async {
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> exerciseRelay(WidgetTester tester, _RelaySpy spy) async {
    expect(find.byType(RelayTestRoute), findsOneWidget);
    expect(find.text('private-peer-id'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(spy.label).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(spy.consent, isTrue);
    await tester.ensureVisible(find.text('Send test message'));
    await tester.tap(find.text('Send test message'));
    await tester.ensureVisible(find.text('Check now'));
    await tester.tap(find.text('Check now'));
    expect(spy.sent, 1);
    expect(spy.checked, 1);
    await tester.binding.handlePopRoute();
    expect(spy.consent, isFalse);
    expect(spy.withdrawals, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(spy.disposed, isTrue);
  }

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('Source privacy navigation ${locale.languageCode}', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      final gateway = _Gateway(
        const {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        devicesResponse: const [
          {
            'deviceId': 'd',
            'role': 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      await show(tester, gateway.response, gateway: gateway, locale: locale);
      await loginForRelay(tester);
      await tester.tap(find.text(tr ? 'Ayarlar' : 'Settings'));
      await tester.pumpAndSettle();
      final privacy = find.text(tr ? 'Gizlilik' : 'Privacy');
      await tester.ensureVisible(privacy);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(find.byType(SourcePrivacyOverviewScreen), findsOneWidget);
      for (final label
          in tr
              ? [
                  'Arama izleme',
                  'SMS görüntüleme ve yanıtlama',
                  'Uygulama bildirimleri',
                ]
              : [
                  'Call monitoring',
                  'SMS viewing and replies',
                  'App notifications',
                ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.byType(SwitchListTile), findsNothing);
      expect(
        find.textContaining(
          tr
              ? 'ayrı paylaşım kontrolleri bu sürümde kullanılamıyor'
              : 'Separate sharing controls for these categories are unavailable',
        ),
        findsOneWidget,
      );
      final contentPrivacy = find.ancestor(
        of: find.text(tr ? 'İçerik gizliliği' : 'Content privacy'),
        matching: find.byType(ApprovedRow),
      );
      expect(contentPrivacy, findsOneWidget);
      expect(tester.widget<ApprovedRow>(contentPrivacy).onAction, isNull);
      expect(
        find.text(
          tr
              ? 'İçerik gizliliği kontrolleri bu sürümde kullanılamıyor.'
              : 'Content privacy controls are unavailable in this version.',
        ),
        findsOneWidget,
      );
      expect(find.text(tr ? 'Kullanılamıyor' : 'Unavailable'), findsOneWidget);
      expect(find.textContaining('Pause'), findsNothing);
      expect(find.textContaining('Duraklat'), findsNothing);
      final chooseApps = find.text(tr ? 'Uygulamaları seç' : 'Choose apps');
      await tester.ensureVisible(chooseApps);
      await tester.tap(chooseApps);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(WatchedAppsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SourcePrivacyOverviewScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
    });
    testWidgets('Source history route and safe clear ${locale.languageCode}', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      final gateway = _Gateway(
        const {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        devicesResponse: const [
          {
            'deviceId': 'd',
            'role': 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      final history = _SourceHistory()..failRead = true;
      await show(
        tester,
        gateway.response,
        gateway: gateway,
        locale: locale,
        history: history,
      );
      await loginForRelay(tester);
      await tester.tap(find.text(tr ? 'Ayarlar' : 'Settings'));
      await tester.pumpAndSettle();
      final destination = find.text(
        tr ? 'Depolama ve geçmiş' : 'Storage and history',
      );
      await tester.ensureVisible(destination);
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(find.byType(HistorySettingsRoute), findsOneWidget);
      expect(
        find.text(
          tr
              ? 'Geçmiş ayarları yüklenemedi.'
              : 'Couldn’t load history settings.',
        ),
        findsOneWidget,
      );
      history.failRead = false;
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Retry'));
      await tester.pumpAndSettle();
      expect(history.clears, 0);
      expect(history.reads, 2);
      expect(
        find.text(
          tr
              ? 'Bu hesap ve cihazda alınan bildirim: 4'
              : 'Received notifications for this account and device: 4',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          tr
              ? 'Bu hesap ve cihazın aldığı uygulama bildirimleri. Önceki yerel kayıtlar ve diğer hesapların geçmişi korunur.'
              : 'Received app notifications for this account and device. Earlier local records and other accounts’ history are kept.',
        ),
        findsOneWidget,
      );
      final clear = find.text(
        tr ? 'Alınan bildirimleri temizle' : 'Clear received notifications',
      );
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Yalnızca bu hesap ve cihazın aldığı uygulama bildirimleri silinecek. Önceki yerel kayıtlar, diğer hesapların geçmişi ve eşleştirme korunur.'
              : 'Only received app notifications for this account and device will be deleted. Earlier local records, other accounts’ history and pairing are kept.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(history.clears, 0);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr ? 'Temizle' : 'Clear'));
      await tester.pumpAndSettle();
      expect(history.clears, 1);
      expect(
        find.text(
          tr
              ? 'Bu hesap ve cihazda alınan bildirim: 0'
              : 'Received notifications for this account and device: 0',
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
    });
    testWidgets(
      'verified revoked Source offers explicit enrollment ${locale.languageCode}',
      (tester) async {
        final tr = locale.languageCode == 'tr';
        final session = _RevokedSession(_Gateway(const {}), _Store());
        await show(tester, const {}, sessionFacade: session, locale: locale);
        await openSignIn(tester);
        await tester.enterText(find.byType(TextField).first, 'a@b.c');
        await tester.enterText(find.byType(TextField).last, 'password');
        final signIn = find.widgetWithText(
          FilledButton,
          tr ? 'Giriş yap' : 'Sign in',
        );
        await tester.tap(signIn);
        await tester.pumpAndSettle();
        final recover = find.text(
          tr ? 'Bu telefonu yeniden kaydet' : 'Enroll this phone again',
        );
        expect(recover, findsNothing);
        expect(session.recoveries, 0);
        session.failure = AccountFailureCode.deviceRevoked;
        await tester.tap(signIn);
        await tester.pumpAndSettle();
        expect(recover, findsOneWidget);
        expect(session.recoveries, 0);
        await tester.tap(recover);
        await tester.pumpAndSettle();
        expect(session.recoveries, 1);
        expect(find.byType(ChooseRoleScreen), findsOneWidget);
      },
    );
    testWidgets(
      'Source Status removal success preserves result ${locale.languageCode}',
      (tester) async {
        final tr = locale.languageCode == 'tr';
        final response = <String, Object?>{
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        };
        final gateway = _Gateway(
          response,
          devicesResponse: const [
            {
              'deviceId': 'd',
              'role': 'SOURCE',
              'status': 'ACTIVE',
              'displayName': 'Source',
              'createdAt': '2026-01-01T00:00:00Z',
            },
          ],
        );
        final store = _Store();
        final session = _UnpairSession(gateway, store);
        await show(
          tester,
          response,
          sessionFacade: session,
          locale: locale,
          loadMainName: () async => 'My Main',
        );
        await loginForRelay(tester);
        await tester.pumpAndSettle();
        final view = find.text(tr ? 'Bağlantıyı gör' : 'View connection');
        await tester.ensureVisible(view);
        await tester.tap(view);
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        );
        await tester.pumpAndSettle();
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(SourceSelfUnpairRoute)),
          listen: false,
        );
        expect(scope.exists(sourceSelfUnpairControllerProvider), isTrue);
        await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'password');
        await tester.pump();
        await tester.tap(
          find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        );
        await tester.pumpAndSettle();
        expect(session.removals, 1);
        expect(store.value, isNull);
        expect(
          find.text(tr ? 'Bağlantı kaldırıldı' : 'Connection removed'),
          findsOneWidget,
        );
        expect(
          find.text(tr ? 'Oturum değişti' : 'Session changed'),
          findsNothing,
        );
        await tester.tap(find.text(tr ? 'Oturum aç' : 'Sign in'));
        await tester.pumpAndSettle();
        expect(find.byType(PrimaryAppShell), findsOneWidget);
        expect(find.byType(SourceSelfUnpairRoute), findsNothing);
        expect(scope.exists(sourceSelfUnpairControllerProvider), isFalse);
      },
    );
    testWidgets(
      'Already paired Source opens removal warning ${locale.languageCode}',
      (tester) async {
        final tr = locale.languageCode == 'tr';
        final pairing = presenter(
          main: false,
          state: const ServerPairingUiState(
            phase: ServerPairingUiPhase.alreadyPaired,
          ),
        );
        addTearDown(pairing.dispose);
        final gateway = _Gateway(
          const {
            'tokens': {
              'accessToken': 'a',
              'refreshToken': 'r',
              'userId': 'u',
              'deviceId': 'd',
            },
          },
          devicesResponse: const [
            {
              'deviceId': 'd',
              'role': 'SOURCE',
              'status': 'ACTIVE',
              'displayName': 'Source',
              'createdAt': '2026-01-01T00:00:00Z',
            },
          ],
        );
        await show(
          tester,
          gateway.response,
          gateway: gateway,
          locale: locale,
          sourcePairingPresenter: pairing,
        );
        await loginForRelay(tester);
        await tester.tap(
          find.text(tr ? 'Eşleştirmeye devam et' : 'Resume pairing'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlreadyPairedScreen), findsOneWidget);
        expect(
          find.text(
            tr
                ? 'Ana Telefon bağlantı durumu bilinmiyor.'
                : 'Main Phone connection status is unknown.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.text(
            tr ? 'Mevcut bağlantıyı kaldır' : 'Remove current connection',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            tr
                ? 'Ana Telefon bağlantısını kaldır'
                : 'Remove Main Phone connection',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(AlreadyPairedScreen), findsOneWidget);
      },
    );
    testWidgets('Source Main information states ${locale.languageCode}', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      final pending = Completer<String?>();
      var reads = 0;
      final gateway = _Gateway(
        const {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        devicesResponse: const [
          {
            'deviceId': 'd',
            'role': 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      await show(
        tester,
        gateway.response,
        gateway: gateway,
        locale: locale,
        loadMainName: () {
          reads++;
          if (reads == 1) return pending.future;
          if (reads == 2) return Future.error(StateError('unavailable'));
          return Future.value('My Main');
        },
      );
      await loginForRelay(tester);
      await tester.tap(find.text(tr ? 'Ayarlar' : 'Settings'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(tr ? 'Ana Telefon bilgisi' : 'Main information'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Tek bir etkin Ana Telefon belirlenemedi.'
              : 'We couldn’t identify one active Main Phone.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        findsNothing,
      );
      ProviderScope.containerOf(
        tester.element(
          find.text(
            tr
                ? 'Tek bir etkin Ana Telefon belirlenemedi.'
                : 'We couldn’t identify one active Main Phone.',
          ),
        ),
        listen: false,
      ).invalidate(sourceMainNameProvider);
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Ana Telefon bilgisi alınamıyor.'
              : 'Main information is unavailable.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
        findsNothing,
      );
      await tester.tap(find.text(tr ? 'Yeniden dene' : 'Try again'));
      await tester.pumpAndSettle();
      expect(find.text('My Main'), findsOneWidget);
      expect(
        find.text(
          tr ? 'Bağlantı durumu bilinmiyor.' : 'Connection status unknown.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(tr ? 'Bağlantıyı kaldır' : 'Remove connection'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Ana Telefon bağlantısını kaldır'
              : 'Remove Main Phone connection',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('My Main'), findsOneWidget);
      await tester.tap(find.text(tr ? 'Geri' : 'Back'));
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
    });
    testWidgets('Source Settings navigation and sign-out ${locale.languageCode}', (
      tester,
    ) async {
      final tr = locale.languageCode == 'tr';
      final gateway = _Gateway(
        const {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        devicesResponse: const [
          {
            'deviceId': 'd',
            'role': 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      final store = _Store();
      final permissionsGateway = _SourcePermissionGateway()
        ..callResult = PermissionState.granted;
      final release = _ReleaseInformation();
      final lifecycleActions = _SourceLifecycleActions();
      final lifecycle = KeyLifecycleController(lifecycleActions);
      addTearDown(lifecycle.dispose);
      await show(
        tester,
        gateway.response,
        gateway: gateway,
        store: store,
        locale: locale,
        textScale: 2,
        releaseInformation: release,
        lifecycleController: lifecycle,
        sourcePermissions: permissionsGateway,
      );
      await loginForRelay(tester);
      final settings = tr ? 'Ayarlar' : 'Settings';
      await tester.ensureVisible(find.text(settings));
      await tester.tap(find.text(settings));
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      final security = tr
          ? 'Anahtarlar ve eşitleme güvenliği'
          : 'Keys and sync security';
      await tester.ensureVisible(find.text(security));
      await tester.tap(find.text(security));
      await tester.pumpAndSettle();
      expect(find.byType(KeyLifecycleRoute), findsOneWidget);
      expect(
        find.text(tr ? 'Etkin anahtar sürümü 10' : 'Active key version 10'),
        findsOneWidget,
      );
      expect(lifecycleActions.reads, 1);
      final refresh = tr ? 'Durumu yenile' : 'Refresh status';
      lifecycleActions.value = DeviceKeyLifecycleState(
        activeKeyVersion: 11,
        keys: const [],
        recoveryRequired: false,
        rotationDueAt: DateTime.utc(2020),
      );
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr ? 'Anahtar döndürme zamanı geldi.' : 'Key rotation is due.',
        ),
        findsOneWidget,
      );
      lifecycleActions.value = const DeviceKeyLifecycleState(
        activeKeyVersion: 12,
        keys: [],
        recoveryRequired: false,
        pendingRotationId: 'private-rotation',
      );
      await tester.tap(find.text(refresh));
      await tester.pumpAndSettle();
      expect(
        find.text(tr ? 'Döndürmeyi onayla' : 'Acknowledge rotation'),
        findsOneWidget,
      );
      expect(find.text('private-rotation'), findsNothing);
      lifecycleActions.value = const DeviceKeyLifecycleState(
        activeKeyVersion: 13,
        keys: [],
        recoveryRequired: true,
      );
      await tester.ensureVisible(find.text(refresh));
      await tester.tap(find.text(refresh));
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr
              ? 'Kurtarma doğrulaması gerekli.'
              : 'Recovery comparison is required.',
        ),
        findsOneWidget,
      );
      expect(lifecycleActions.refreshes, 3);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      lifecycleActions.value = const DeviceKeyLifecycleState(
        activeKeyVersion: 14,
        keys: [],
        recoveryRequired: false,
      );
      await tester.ensureVisible(find.text(security));
      await tester.tap(find.text(security));
      await tester.pumpAndSettle();
      expect(
        find.text(tr ? 'Etkin anahtar sürümü 14' : 'Active key version 14'),
        findsOneWidget,
      );
      expect(lifecycleActions.reads, 2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final updates = find.text(
        tr ? 'Güncellemeleri kontrol et' : 'Check for updates',
      );
      await tester.ensureVisible(updates);
      await tester.tap(updates);
      await tester.pumpAndSettle();
      final releaseRoute = find.byType(ReleaseInformationRoute);
      expect(releaseRoute, findsOneWidget);
      expect(find.textContaining('1.2.3+45'), findsOneWidget);
      expect(release.reads, 1);
      expect(release.checks, isEmpty);
      final back = find.descendant(
        of: releaseRoute,
        matching: find.text(tr ? 'Geri' : 'Back'),
      );
      expect(back, findsOneWidget);
      final check = find.descendant(of: releaseRoute, matching: updates).last;
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(release.checks, ['1.2.3+45']);
      expect(
        find.text(
          tr
              ? 'Yüklü sürüm, kontrol edilen en son kararlı sürümle aynı.'
              : 'The installed version matches the latest checked stable release.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          tr
              ? 'Kontrol edilen son kararlı sürüm: 1.2.3'
              : 'Latest checked stable version: 1.2.3',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      final reliability = find.text(
        SettingsDestination.reliability.title(
          tester.element(find.byType(RoleSettingsScreen)),
        ),
      );
      await tester.ensureVisible(reliability);
      await tester.tap(reliability);
      await tester.pumpAndSettle();
      expect(find.byType(ReliabilitySettingsRoute), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      final selectedApps = find.text(
        SettingsDestination.selectedApps.title(
          tester.element(find.byType(RoleSettingsScreen)),
        ),
      );
      await tester.ensureVisible(selectedApps);
      await tester.tap(selectedApps);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(WatchedAppsScreen), findsOneWidget);
      expect(store.value, isNotNull);
      expect(store.clearCount, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      for (final destination in [SettingsDestination.removeConnection]) {
        final row = tester.widget<SettingsNavigationRow>(
          find.byWidgetPredicate(
            (widget) =>
                widget is SettingsNavigationRow &&
                widget.icon == destination.icon,
          ),
        );
        expect(row.onTap, isNull);
        expect(
          row.summary!.toLowerCase(),
          contains(tr ? 'kullanılamıyor' : 'unavailable'),
        );
      }
      final diagnostics = find.text(
        tr ? 'Gelişmiş tanılama' : 'Advanced diagnostics',
      );
      await tester.ensureVisible(diagnostics);
      await tester.tap(diagnostics);
      await tester.pumpAndSettle();
      final route = find.byType(PassiveDiagnosticsRoute);
      expect(
        tester.widget<PassiveDiagnosticsRoute>(route).role,
        SettingsRole.source,
      );
      expect(find.descendant(of: route, matching: diagnostics), findsOneWidget);
      final report = tester.widget<Text>(
        find.byKey(const ValueKey('passive-diagnostics-report')),
      );
      expect(
        report.data,
        tr
            ? 'Rol: Kaynak Telefon\nDil: Türkçe\nAktarım ve teslim: Doğrulanmadı'
            : 'Role: Source Phone\nLanguage: English\nForwarding and delivery: Not verified',
      );
      final diagnosticsBack = find.descendant(
        of: route,
        matching: find.text(tr ? 'Geri' : 'Back'),
      );
      await tester.ensureVisible(diagnosticsBack);
      await tester.tap(diagnosticsBack);
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      final permissions = tr ? 'Android izinleri' : 'Android permissions';
      await tester.ensureVisible(find.text(permissions));
      await tester.tap(find.text(permissions));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RolePermissionsRoute>(find.byType(RolePermissionsRoute))
            .isMain,
        isFalse,
      );
      final savedSession = store.value;
      final phoneAction = tr
          ? 'İzin iste: Telefon'
          : 'Request permission: Phone';
      await tester.ensureVisible(find.text(phoneAction));
      await tester.tap(find.text(phoneAction));
      await tester.pumpAndSettle();
      expect(permissionsGateway.calls, 1);
      expect(
        permissionsGateway.states[PermissionKind.calls],
        PermissionState.granted,
      );
      final listenerAction = tr
          ? 'Bildirim erişimini incele'
          : 'Review notification access';
      await tester.ensureVisible(find.text(listenerAction));
      await tester.tap(find.text(listenerAction));
      await tester.pumpAndSettle();
      expect(permissionsGateway.notificationSettings, 1);
      permissionsGateway.states[PermissionKind.appAccess] =
          PermissionState.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(tr ? 'İzin verildi' : 'Granted'), findsWidgets);
      expect(store.value, savedSession);
      expect(gateway.devicesResponse.single['status'], 'ACTIVE');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.text(
          tr ? 'Bazı özellikler ayar gerektiriyor' : 'Some features need setup',
        ),
        findsOneWidget,
      );
      expect(store.value, isNotNull);
      await tester.ensureVisible(find.text(settings));
      await tester.tap(find.text(settings));
      await tester.pumpAndSettle();
      final signOut = tr ? 'Çıkış yap' : 'Sign out';
      await tester.ensureVisible(find.text(signOut));
      await tester.tap(find.text(signOut));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.tap(find.text(tr ? 'Vazgeç' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(store.value, isNotNull);
      await tester.ensureVisible(find.text(signOut));
      await tester.tap(find.text(signOut));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(signOut));
      await tester.tap(find.text(signOut));
      await tester.pumpAndSettle();
      expect(store.value, isNull);
      expect(gateway.logoutRequests, 1);
      expect(find.byType(RoleSettingsScreen), findsNothing);
      expect(find.byType(KeyLifecycleRoute), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoleSettingsScreen), findsNothing);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WelcomeScreen)),
      );
      expect(
        find.widgetWithText(FilledButton, l10n.authSignIn),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(OutlinedButton, l10n.authCreateAccount),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Source security handles controller loading and failed read', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final actions = _SourceLifecycleActions()
      ..pendingLoad = Completer<DeviceKeyLifecycleState>();
    final controller = KeyLifecycleController(actions);
    addTearDown(controller.dispose);
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      lifecycleController: controller,
    );
    await loginForRelay(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keys and sync security'));
    await tester.tap(find.text('Keys and sync security'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ApprovedSkeleton), findsWidgets);
    actions.pendingLoad!.completeError(
      const KeyLifecycleException('NETWORK_UNAVAILABLE'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Security status could not be loaded.'), findsOneWidget);
    expect(find.text('NETWORK_UNAVAILABLE'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Active key version 10'), findsOneWidget);
    expect(actions.refreshes, 1);
  });

  testWidgets('Source security composition loading error and unavailable', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final first = Completer<KeyLifecycleController?>();
    var compositions = 0;
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      lifecycleFactory: (ref) {
        compositions++;
        return compositions == 1 ? first.future : Future.value(null);
      },
    );
    await loginForRelay(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keys and sync security'));
    await tester.tap(find.text('Keys and sync security'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ApprovedSkeleton), findsWidgets);
    first.completeError(StateError('private implementation detail'));
    await tester.pumpAndSettle();
    expect(find.text('Security status could not be loaded.'), findsOneWidget);
    expect(find.textContaining('private implementation detail'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keys and sync security'));
    await tester.tap(find.text('Keys and sync security'));
    await tester.pumpAndSettle();
    expect(find.text('Security status is unavailable.'), findsOneWidget);
  });

  testWidgets(
    'Source sign-out and replacement discard pending security state',
    (tester) async {
      final gateway = _Gateway(
        {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        devicesResponse: const [
          {
            'deviceId': 'd',
            'role': 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Source',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      final store = _Store();
      final oldRead = Completer<DeviceKeyLifecycleState>();
      final oldActions = _SourceLifecycleActions()..pendingLoad = oldRead;
      final newActions = _SourceLifecycleActions()
        ..value = const DeviceKeyLifecycleState(
          activeKeyVersion: 20,
          keys: [],
          recoveryRequired: false,
        );
      var created = 0;
      var disposed = 0;
      await show(
        tester,
        gateway.response,
        gateway: gateway,
        store: store,
        lifecycleFactory: (ref) async {
          final controller = KeyLifecycleController(
            created++ == 0 ? oldActions : newActions,
          );
          ref.onDispose(() {
            disposed++;
            controller.dispose();
          });
          return controller;
        },
      );
      await loginForRelay(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Keys and sync security'));
      await tester.tap(find.text('Keys and sync security'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ApprovedSkeleton), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out').last);
      await tester.pumpAndSettle();
      expect(store.value, isNull);
      expect(disposed, greaterThanOrEqualTo(1));
      (gateway.response['tokens']! as Map<String, Object?>)
        ..['accessToken'] = 'new-access'
        ..['refreshToken'] = 'new-refresh'
        ..['userId'] = 'new-user';
      await loginForRelay(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Keys and sync security'));
      await tester.tap(find.text('Keys and sync security'));
      await tester.pumpAndSettle();
      expect(store.value?.userId, 'new-user');
      expect(find.text('Active key version 20'), findsOneWidget);
      oldRead.complete(
        const DeviceKeyLifecycleState(
          activeKeyVersion: 99,
          keys: [],
          recoveryRequired: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Active key version 20'), findsOneWidget);
      expect(find.text('Active key version 99'), findsNothing);
      expect(find.text('Recovery comparison is required.'), findsNothing);
    },
  );

  testWidgets('Source language changes persist and Back returns to settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_locale': 'en'});
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      useLocaleProvider: true,
    );
    await loginForRelay(tester);
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Language'));
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(LanguageSettingsScreen),
        matching: find.text('Language'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'English'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(LanguageSettingsScreen),
        matching: find.text('Dil'),
      ),
      findsOneWidget,
    );
    final selected = find.widgetWithText(ListTile, 'Türkçe');
    expect(tester.widget<ListTile>(selected).selected, isTrue);
    expect(
      find.descendant(of: selected, matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('app_locale'),
      'tr',
    );
    await tester.tap(find.text('Geri'));
    await tester.pumpAndSettle();
    expect(find.byType(RoleSettingsScreen), findsOneWidget);
    expect(find.text('Dil'), findsOneWidget);
    final history = tester.widget<SettingsNavigationRow>(
      find.byWidgetPredicate(
        (widget) =>
            widget is SettingsNavigationRow &&
            widget.icon == SettingsDestination.history.icon,
      ),
    );
    expect(history.onTap, isNotNull);
  });

  testWidgets('Main relay route is manual and logout discards old peer', (
    tester,
  ) async {
    final response = {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'first',
        'deviceId': 'd',
      },
    };
    final store = _Store();
    final spies = <_RelaySpy>[];
    await show(
      tester,
      response,
      store: store,
      relayFactory: () {
        final spy = _RelaySpy(
          store.value?.userId == 'first' ? 'Old phone' : 'New phone',
        );
        spies.add(spy);
        return spy;
      },
    );
    await loginForRelay(tester);
    await tester.tap(find.byTooltip('Relay test'));
    await tester.pumpAndSettle();
    await exerciseRelay(tester, spies.single);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    response['tokens']!['userId'] = 'second';
    await loginForRelay(tester);
    await tester.tap(find.byTooltip('Relay test'));
    await tester.pumpAndSettle();
    expect(spies.length, greaterThanOrEqualTo(2));
    expect(spies.last.consent, isFalse);
    expect(find.text('Old phone'), findsNothing);
    await exerciseRelay(tester, spies.last);
  });

  for (final isMain in [true, false]) {
    testWidgets('${isMain ? 'Main' : 'Source'} opens role permissions', (
      tester,
    ) async {
      const response = {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      };
      final gateway = _Gateway(
        response,
        devicesResponse: [
          {
            'deviceId': 'd',
            'role': isMain ? 'MAIN' : 'SOURCE',
            'status': 'ACTIVE',
            'displayName': 'Phone',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ],
      );
      await show(tester, response, gateway: gateway);
      await loginForRelay(tester);
      await tester.tap(
        isMain
            ? find.byTooltip('Permissions')
            : find.text('Android permissions'),
      );
      await tester.pumpAndSettle();
      final route = tester.widget<RolePermissionsRoute>(
        find.byType(RolePermissionsRoute),
      );
      expect(route.isMain, isMain);
      expect(find.text('Permissions and privacy'), findsOneWidget);
      expect(find.text('Denied'), findsOneWidget);
      expect(find.text('Phone'), isMain ? findsNothing : findsOneWidget);
      await tester.ensureVisible(find.text('Not now'));
      await tester.tap(find.text('Not now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(RolePermissionsRoute), findsNothing);
    });
  }

  testWidgets('Main fences notification taps during confirmation and failure', (
    tester,
  ) async {
    const response = {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    };
    addTearDown(NotificationRouter.instance.consume);
    await show(tester, response, authenticatedSession: _SignOutFailure());
    await loginForRelay(tester);

    void dispatch() {
      NotificationRouter.instance.dispatch(
        const NotificationPayload(type: 'sms', address: 'private-number'),
      );
      NotificationRouter.instance.dispatch(
        const NotificationPayload(type: 'mirrored_notification', id: 'private'),
      );
    }

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    dispatch();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SmsThreadScreen), findsNothing);
    expect(find.byType(NotificationGroupDetailScreen), findsNothing);
    expect(find.text('Do you want to sign out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    NotificationRouter.instance.dispatch(
      const NotificationPayload(type: 'sms', address: 'private-number'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(SmsThreadScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    dispatch();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SmsThreadScreen), findsNothing);
    expect(find.byType(NotificationGroupDetailScreen), findsNothing);
    expect(
      find.text('Couldn’t clear the session on this phone. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('returning Source reaches manual relay test and withdraws', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final spy = _RelaySpy('Main phone');
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      relayFactory: () => spy,
    );
    await loginForRelay(tester);
    await tester.tap(find.text('Relay test'));
    await tester.pumpAndSettle();
    await exerciseRelay(tester, spy);
    expect(find.text('Some features need setup'), findsOneWidget);
  });

  test('vault installation failure clears only the enrolled session', () async {
    final gateway = _Gateway(
      const {},
      enrollResponse: const {
        'accessToken': 'enrolled-access',
        'refreshToken': 'enrolled-refresh',
        'userId': 'user',
        'deviceId': 'device',
      },
    );
    final store = _Store();
    final release = Completer<void>()..complete();
    final facade = DeviceEnrollmentFacade(
      AccountSessionFacade(gateway: gateway, tokenStore: store),
      vaultFor: (_) => _DelayedFailingVault(Completer<void>(), release),
    );

    final result = await facade.enroll(
      challenge: challenge(),
      role: EnrollmentRole.main,
      platform: 'android',
      appVersion: '0.4.0',
      displayName: 'Android phone',
    );

    expect(
      result,
      isA<AccountFailureResult<void>>().having(
        (failure) => failure.failure.code,
        'failure code',
        AccountFailureCode.unavailable,
      ),
    );
    expect(store.value, isNull);
  });

  test('delayed vault failure cannot clear a newer login session', () async {
    final gateway = _Gateway(
      {
        'tokens': {
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
          'userId': 'new-user',
          'deviceId': 'new-device',
        },
      },
      enrollResponse: const {
        'accessToken': 'enrolled-access',
        'refreshToken': 'enrolled-refresh',
        'userId': 'user',
        'deviceId': 'device',
      },
    );
    final store = _Store();
    final account = AccountSessionFacade(gateway: gateway, tokenStore: store);
    final started = Completer<void>();
    final release = Completer<void>();
    final facade = DeviceEnrollmentFacade(
      account,
      vaultFor: (_) => _DelayedFailingVault(started, release),
    );

    final enrollment = facade.enroll(
      challenge: challenge(),
      role: EnrollmentRole.main,
      platform: 'android',
      appVersion: '0.4.0',
      displayName: 'Android phone',
    );
    await started.future;
    await account.login(
      const AccountCredentials(email: 'new@example.test', password: 'password'),
      deviceId: 'new-device',
    );
    release.complete();

    expect(enrollment, completion(isA<AccountFailureResult<void>>()));
    expect(store.value?.accessToken, 'new-access');
    expect(store.value?.deviceId, 'new-device');
  });

  testWidgets('authenticated LoginOutcome reaches Home', (tester) async {
    final permission = _MainPermissionGateway();
    await show(tester, {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    }, mainPermissions: permission);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PrimaryAppShell), findsNothing);
    expect(find.byType(MainNotificationPermissionScreen), findsNothing);
    expect(permission.checkedKinds, isEmpty);
  });

  testWidgets('Main opens pairing from Home and can go back', (tester) async {
    final presenter = PairingFlowPresenter(
      isMain: true,
      controller: ServerPairingController(
        ServerPairingFacade(
          gateway: _PairingGateway(),
          tokenStore: _Store(),
          signer: _PairingSigner(),
        ),
      ),
    );
    addTearDown(presenter.dispose);
    await show(tester, const {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    }, mainPairingPresenter: presenter);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Add Source Phone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ApprovedPairingFlow), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ApprovedPairingFlow), findsNothing);
    expect(find.byTooltip('Add Source Phone'), findsOneWidget);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets(
      'Home enters eligibility, failure and retry (${locale.languageCode})',
      (tester) async {
        final gateway = _PairingGateway()..pendingEligibility = Completer();
        final pairing = PairingFlowPresenter(
          isMain: true,
          controller: ServerPairingController(
            ServerPairingFacade(
              gateway: gateway,
              tokenStore: _Store()
                ..value = const AccountTokenSet(
                  accessToken: 'a',
                  refreshToken: 'r',
                  userId: 'u',
                  deviceId: 'd',
                ),
              signer: _PairingSigner(),
            ),
          ),
        );
        addTearDown(pairing.dispose);
        await show(
          tester,
          const {
            'tokens': {
              'accessToken': 'a',
              'refreshToken': 'r',
              'userId': 'u',
              'deviceId': 'd',
            },
          },
          mainPairingPresenter: pairing,
          locale: locale,
        );
        await openSignIn(tester);
        await tester.enterText(find.byType(TextField).first, 'a@b.c');
        await tester.enterText(find.byType(TextField).last, 'password');
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final tr = locale.languageCode == 'tr';
        await tester.tap(
          find.byTooltip(tr ? 'Kaynak Telefon ekle' : 'Add Source Phone'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(PairingEligibilityScreen), findsOneWidget);
        expect(pairing.eligibilityChecking, isTrue);
        expect(gateway.createCalls, 0);
        gateway.pendingEligibility!.completeError(
          const ServerPairingApiException('NETWORK'),
        );
        gateway.pendingEligibility = null;
        await tester.pump();
        expect(find.text(tr ? 'Tekrar dene' : 'Try again'), findsOneWidget);
        expect(gateway.createCalls, 0);
        await tester.tap(find.text(tr ? 'Tekrar dene' : 'Try again'));
        await tester.pump();
        await tester.pump();
        expect(find.byType(SourceListScreen), findsOneWidget);
        expect(
          find.text(tr ? '0 / 5 Kaynak Telefon' : '0 / 5 Source Phones'),
          findsOneWidget,
        );
        expect(gateway.createCalls, 0);
      },
    );
  }

  testWidgets('Settings pairing creates server code and QR', (tester) async {
    final gateway = _PairingGateway()..createSucceeds = true;
    final pairing = PairingFlowPresenter(
      isMain: true,
      controller: ServerPairingController(
        ServerPairingFacade(
          gateway: gateway,
          tokenStore: _Store()
            ..value = const AccountTokenSet(
              accessToken: 'a',
              refreshToken: 'r',
              userId: '00000000-0000-4000-8000-000000000010',
              deviceId: '00000000-0000-4000-8000-000000000011',
            ),
          signer: _PairingSigner(),
        ),
      ),
    );
    addTearDown(pairing.dispose);
    await show(tester, const {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    }, mainPairingPresenter: pairing);
    await openSignIn(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(SignInScreen)));
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(FilledButton, l10n.authSignIn));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(l10n.navSettings));
    await tester.pump();
    final pairButton = find.widgetWithText(
      FilledButton,
      l10n.settingsPairDevice,
    );
    await tester.scrollUntilVisible(
      pairButton,
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(pairButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SourceListScreen), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SourceListScreen),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pump();
    expect(find.byType(PairingIntroductionScreen), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(PairingIntroductionScreen),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final codeScreen = tester.widget<MainPairingCodeScreen>(
      find.byType(MainPairingCodeScreen),
    );
    expect(codeScreen.code, 'ABCDEFGHJK');
    expect(codeScreen.payload, contains('ABCDEFGHJK'));
    expect(find.byType(QrImageView), findsOneWidget);
    expect(gateway.createCalls, 1);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets(
      'Settings pairing opens capacity and rechecks after management ${locale.languageCode}',
      (tester) async {
        final tr = locale.languageCode == 'tr';
        final gateway = _PairingGateway()..current = 5;
        final pairing = PairingFlowPresenter(
          isMain: true,
          controller: ServerPairingController(
            ServerPairingFacade(
              gateway: gateway,
              tokenStore: _Store()
                ..value = const AccountTokenSet(
                  accessToken: 'a',
                  refreshToken: 'r',
                  userId: 'u',
                  deviceId: 'd',
                ),
              signer: _PairingSigner(),
            ),
          ),
        );
        addTearDown(pairing.dispose);
        await show(
          tester,
          const {
            'tokens': {
              'accessToken': 'a',
              'refreshToken': 'r',
              'userId': 'u',
              'deviceId': 'd',
            },
          },
          mainPairingPresenter: pairing,
          locale: locale,
        );
        await openSignIn(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SignInScreen)),
        );
        await tester.enterText(find.byType(TextField).first, 'a@b.c');
        await tester.enterText(find.byType(TextField).last, 'password');
        await tester.tap(find.widgetWithText(FilledButton, l10n.authSignIn));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(l10n.navSettings));
        await tester.pump();
        final pairButton = find.widgetWithText(
          FilledButton,
          l10n.settingsPairDevice,
        );
        await tester.scrollUntilVisible(
          pairButton,
          400,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(pairButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        await tester.pump();
        await tester.tap(find.text(tr ? 'Sınırı gör' : 'View device limit'));
        await tester.pump();
        expect(find.byType(PairingLimitScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(SourceListScreen), findsOneWidget);
        await tester.tap(find.text(tr ? 'Sınırı gör' : 'View device limit'));
        await tester.pump();
        await tester.tap(find.text(tr ? 'Cihazları yönet' : 'Manage devices'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(MainSourceDevicesRoute), findsOneWidget);
        gateway.current = 4;
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(SourceListScreen), findsOneWidget);
        expect(pairing.state.capacity?.current, 4);
        expect(gateway.createCalls, 0);
      },
    );
  }

  testWidgets('Main completion opens read-only devices and returns Home', (
    tester,
  ) async {
    final pairing = presenter(
      main: true,
      state: completed(ServerPairingRole.main),
    );
    addTearDown(pairing.dispose);
    await show(tester, const {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    }, mainPairingPresenter: pairing);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Add Source Phone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('View devices'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Main phone'), findsOneWidget);
    expect(find.byType(ApprovedPairingFlow), findsNothing);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Add Source Phone'), findsOneWidget);
  });

  testWidgets(
    'registered devices are read-only, sanitized, and not reused after logout',
    (tester) async {
      final response = <String, Object?>{
        'tokens': {
          'accessToken': 'private-access-token',
          'refreshToken': 'private-refresh-token',
          'userId': 'private-user-id',
          'deviceId': 'current-device-id',
        },
      };
      Map<String, Object?> device(String id, String name) => {
        'deviceId': id,
        'role': 'MAIN',
        'status': 'ACTIVE',
        'displayName': name,
        'createdAt': '2026-01-01T00:00:00Z',
      };
      final devices = [
        device('current-device-id', 'current-device-id'),
        device('private-id', ' '),
        device('ok', 'Family'),
      ];
      final gateway = _Gateway(response, devicesResponse: devices);
      final pairing = PairingFlowPresenter(
        isMain: true,
        controller: ServerPairingController(
          ServerPairingFacade(
            gateway: _PairingGateway()..current = 5,
            tokenStore: _Store()
              ..value = const AccountTokenSet(
                accessToken: 'a',
                refreshToken: 'r',
                userId: 'u',
                deviceId: 'd',
              ),
            signer: _PairingSigner(),
          ),
        ),
      );
      addTearDown(pairing.dispose);
      await show(
        tester,
        response,
        gateway: gateway,
        mainPairingPresenter: pairing,
      );
      Future<void> login() async {
        await openSignIn(tester);
        await tester.enterText(find.byType(TextField).first, 'a@b.c');
        await tester.enterText(find.byType(TextField).last, 'password');
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      Future<void> openDevices() async {
        await tester.tap(find.byTooltip('Security'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Registered devices'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await login();
      await openDevices();
      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Phone'), findsNWidgets(2));
      expect(find.text('private-id'), findsNothing);
      expect(find.text('current-device-id'), findsNothing);
      expect(find.text('Remove connection'), findsNothing);
      expect(find.text('This device'), findsOneWidget);
      expect(find.text('Registration status: Active'), findsNWidgets(3));
      final details = find.text('View details').first;
      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pump();
      expect(find.text('Device details'), findsOneWidget);
      expect(find.text('This device'), findsOneWidget);
      expect(find.text('current-device-id'), findsNothing);
      expect(find.text('Registration status: Active'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byTooltip('Add Source Phone'), findsOneWidget);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      devices
        ..clear()
        ..add(device('current-device-id', 'Second account'));
      (response['tokens']! as Map<String, String>)['userId'] = 'second-user';
      await login();
      await openDevices();
      expect(find.text('Second account'), findsOneWidget);
      expect(find.text('Family'), findsNothing);
      expect(find.text('This device'), findsOneWidget);
    },
  );

  testWidgets('Main retry re-runs pairing composition after failure', (
    tester,
  ) async {
    var attempts = 0;
    await show(
      tester,
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      pairingComposition: () async {
        attempts++;
        if (attempts == 1) throw StateError('unavailable');
        return ServerPairingFacade(
          gateway: _PairingGateway(),
          tokenStore: _Store(),
          signer: _PairingSigner(),
        );
      },
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Add Source Phone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Pairing unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(attempts, 2);
    expect(find.byType(ApprovedPairingFlow), findsOneWidget);
  });

  testWidgets('authenticated source returns to source status', (tester) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
        {
          'deviceId': 'private-main-id',
          'role': 'MAIN',
          'status': 'ACTIVE',
          'displayName': 'Family phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    await show(tester, gateway.response, gateway: gateway);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Some features need setup'), findsOneWidget);
    expect(find.text('Source protection is active'), findsNothing);
    expect(find.text('Family phone'), findsOneWidget);
    expect(find.text('private-main-id'), findsNothing);
    await tester.tap(find.text('View connection'));
    await tester.pumpAndSettle();
    expect(find.text('Connection status unknown.'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review missing features'));
    await tester.pumpAndSettle();
    expect(find.text('Call monitoring'), findsOneWidget);
    expect(find.text('SMS viewing and replies'), findsNothing);
    expect(find.text('Service status notification'), findsOneWidget);
    expect(find.text('Open Settings'), findsWidgets);
  });

  testWidgets('returning Source can resume and cancel pairing', (tester) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final presenter = PairingFlowPresenter(
      isMain: false,
      controller: ServerPairingController(
        ServerPairingFacade(
          gateway: _PairingGateway(),
          tokenStore: _Store(),
          signer: _PairingSigner(),
        ),
      ),
    );
    addTearDown(presenter.dispose);
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      sourcePairingPresenter: presenter,
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume pairing'));
    await tester.pumpAndSettle();
    expect(find.byType(ApprovedPairingFlow), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Some features need setup'), findsOneWidget);
    expect(find.text('Source protection is active'), findsNothing);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final retry in [true, false]) {
      testWidgets(
        'Source activation failure ${locale.languageCode} ${retry ? 'retry' : 'back'}',
        (tester) async {
          final tr = locale.languageCode == 'tr';
          final gateway = _Gateway(
            const {
              'tokens': {
                'accessToken': 'a',
                'refreshToken': 'r',
                'userId': 'u',
                'deviceId': 'd',
              },
            },
            devicesResponse: const [
              {
                'deviceId': 'd',
                'role': 'SOURCE',
                'status': 'ACTIVE',
                'displayName': 'Source phone',
                'createdAt': '2026-01-01T00:00:00Z',
              },
            ],
          );
          final pairing = presenter(
            main: false,
            state: completed(ServerPairingRole.source),
          );
          final activator = _FailOnceSourceActivator();
          final store = _Store();
          addTearDown(pairing.dispose);
          await show(
            tester,
            gateway.response,
            gateway: gateway,
            store: store,
            locale: locale,
            sourcePairingPresenter: pairing,
            sourceRoleActivator: activator,
          );
          await loginForRelay(tester);
          await tester.tap(
            find.text(tr ? 'Eşleştirmeye devam et' : 'Resume pairing'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pump();
          expect(activator.calls, 1);
          final progressText = tr
              ? 'Kaynak hazırlanıyor…'
              : 'Preparing Source…';
          expect(find.text(progressText), findsOneWidget);
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.liveRegion == true &&
                  widget.child is Column,
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator),
                )
                .semanticsLabel,
            tr ? 'Kaynak hazırlanıyor' : 'Preparing Source',
          );
          activator.first.complete(SourceRoleActivationResult.unavailable);
          await tester.pumpAndSettle();
          expect(
            find.text(
              tr
                  ? 'Kaynak etkinleştirme kullanılamıyor'
                  : 'Source activation unavailable',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              tr
                  ? 'Eşleştirme tamamlandı, ancak bu telefonda Kaynak modu başlatılamadı.'
                  : 'Pairing completed, but this phone could not start Source mode.',
            ),
            findsOneWidget,
          );
          expect(find.byType(ApprovedPage), findsOneWidget);
          expect(find.byType(ApprovedPairingFlow), findsNothing);
          expect(find.text(tr ? 'Yeniden dene' : 'Try again'), findsOneWidget);
          expect(
            find.text(tr ? 'Eşleştirmeye dön' : 'Back to pairing'),
            findsOneWidget,
          );
          expect(store.value, isNotNull);
          expect(store.clearCount, 0);
          await tester.tap(
            find.text(
              retry
                  ? (tr ? 'Yeniden dene' : 'Try again')
                  : (tr ? 'Eşleştirmeye dön' : 'Back to pairing'),
            ),
          );
          await tester.pump();
          if (retry) {
            expect(find.text(progressText), findsOneWidget);
            activator.second.complete(SourceRoleActivationResult.activated);
          }
          await tester.pumpAndSettle();
          expect(activator.calls, retry ? 2 : 1);
          if (retry) {
            expect(
              find.text(
                tr
                    ? 'Bazı özellikler ayar gerektiriyor'
                    : 'Some features need setup',
              ),
              findsOneWidget,
            );
          } else {
            expect(find.byType(ApprovedPairingFlow), findsOneWidget);
            expect(find.text(tr ? 'Devam et' : 'Continue'), findsOneWidget);
          }
          expect(store.value, isNotNull);
          expect(store.clearCount, 0);
        },
      );
    }
  }

  testWidgets('disposed shell ignores delayed Source activation', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final pairing = presenter(
      main: false,
      state: completed(ServerPairingRole.source),
    );
    final activator = _FailOnceSourceActivator();
    addTearDown(pairing.dispose);
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      sourcePairingPresenter: pairing,
      sourceRoleActivator: activator,
    );
    await loginForRelay(tester);
    await tester.tap(find.text('Resume pairing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Preparing Source…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    activator.first.complete(SourceRoleActivationResult.activated);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning Source activates only after recovered completion', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    final pairing = presenter(
      main: false,
      state: completed(ServerPairingRole.source),
    );
    final activator = _SuccessfulSourceActivator();
    addTearDown(pairing.dispose);
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      sourcePairingPresenter: pairing,
      sourceRoleActivator: activator,
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(activator.calls, 0);
    await tester.tap(find.text('Resume pairing'));
    await tester.pumpAndSettle();
    expect(activator.calls, 0);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(activator.calls, 1);
    expect(find.text('Some features need setup'), findsOneWidget);
    expect(find.text('Source protection is active'), findsNothing);
  });

  testWidgets('returning Source retry re-runs pairing composition', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source phone',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    var attempts = 0;
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      pairingComposition: () async {
        attempts++;
        if (attempts == 1) throw StateError('unavailable');
        return ServerPairingFacade(
          gateway: _PairingGateway(),
          tokenStore: _Store(),
          signer: _PairingSigner(),
        );
      },
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume pairing'));
    await tester.pumpAndSettle();
    expect(find.text('Pairing unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.byType(ApprovedPairingFlow), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Some features need setup'), findsOneWidget);
  });

  testWidgets('unknown authenticated role never opens Main', (tester) async {
    final gateway = _Gateway(const {
      'tokens': {
        'accessToken': 'a',
        'refreshToken': 'r',
        'userId': 'u',
        'deviceId': 'd',
      },
    }, devicesResponse: const []);
    await show(tester, gateway.response, gateway: gateway);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byType(PrimaryAppShell), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('permission check failure offers a working retry', (
    tester,
  ) async {
    var checks = 0;
    final gateway = _Gateway(
      const {
        'tokens': {
          'accessToken': 'a',
          'refreshToken': 'r',
          'userId': 'u',
          'deviceId': 'd',
        },
      },
      devicesResponse: const [
        {
          'deviceId': 'd',
          'role': 'SOURCE',
          'status': 'ACTIVE',
          'displayName': 'Source',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      ],
    );
    await show(
      tester,
      gateway.response,
      gateway: gateway,
      loadPermissions: () async {
        if (++checks == 1) throw StateError('unavailable');
        return {SourcePermission.calls: PermissionState.denied};
      },
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(checks, 2);
    expect(find.text('Permission status unknown'), findsWidgets);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Source protection is active'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(checks, 3);
    expect(find.text('Permission status unknown'), findsWidgets);
  });
  testWidgets('enrollment result opens role selection', (tester) async {
    await show(tester, {
      'enrollment': {
        'enrollmentToken': 't',
        'enrollmentChallenge': 'Y2hhbGxlbmdl',
      },
    });
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.text('How will you use this phone?'), findsOneWidget);
    expect(find.byType(PrimaryAppShell), findsOneWidget);
  });

  testWidgets('source enrollment opens pairing and never Main Home', (
    tester,
  ) async {
    final gateway = _Gateway(
      const {
        'enrollment': {
          'enrollmentToken': 'enrollment-token',
          'enrollmentChallenge': 'Y2hhbGxlbmdl',
        },
      },
      enrollResponse: const {
        'accessToken': 'access',
        'refreshToken': 'refresh',
        'userId': 'user',
        'deviceId': 'device',
      },
    );
    final store = _Store();
    final session = AccountSessionFacade(gateway: gateway, tokenStore: store);
    final vaultStorage = _KeyStore();
    final sourcePresenter = presenter(
      main: false,
      state: completed(ServerPairingRole.source),
    );
    addTearDown(sourcePresenter.dispose);

    await show(
      tester,
      gateway.response,
      sessionFacade: session,
      enrollmentFacade: DeviceEnrollmentFacade(
        session,
        vaultFor: (tokens) => DeviceKeyVault(
          userId: tokens.userId,
          deviceId: tokens.deviceId,
          storage: vaultStorage,
        ),
      ),
      sourcePairingPresenter: sourcePresenter,
      sourceRoleActivator: _SuccessfulSourceActivator(),
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Source Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Register this device'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Source Phone added'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Set up Source features'), findsOneWidget);
    for (var step = 0; step < 8; step++) {
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Some features need setup'), findsOneWidget);
    expect(find.text('Source protection is active'), findsNothing);
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.text('Review missing features'));
    await tester.pumpAndSettle();
    expect(find.text('Call monitoring'), findsOneWidget);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    for (final mode in ['grant', 'deny', 'skip', 'failure', 'unknown']) {
      final skip = mode == 'skip' || mode == 'unknown';
      testWidgets(
        'fresh Source permission setup ${locale.languageCode} $mode',
        (tester) async {
          final tr = locale.languageCode == 'tr';
          final gateway = _Gateway(
            const {
              'enrollment': {
                'enrollmentToken': 'enrollment-token',
                'enrollmentChallenge': 'Y2hhbGxlbmdl',
              },
            },
            enrollResponse: const {
              'accessToken': 'access',
              'refreshToken': 'refresh',
              'userId': 'user',
              'deviceId': 'device',
            },
          );
          final store = _Store();
          final session = AccountSessionFacade(
            gateway: gateway,
            tokenStore: store,
          );
          final vaultStorage = _KeyStore();
          final permission = _SourcePermissionGateway();
          permission.throwRequests = mode == 'failure';
          final settings = _SourceSettings();
          var battery = mode == 'unknown'
              ? PermissionState.unknown
              : PermissionState.denied;
          if (mode == 'unknown') {
            permission.states[PermissionKind.calls] = PermissionState.unknown;
            permission.states[PermissionKind.sms] = PermissionState.unknown;
            permission.states[PermissionKind.notifications] =
                PermissionState.unknown;
            permission.states[PermissionKind.contacts] =
                PermissionState.unknown;
          }
          if (mode == 'grant') {
            permission.callResult = PermissionState.granted;
            permission.smsResult = PermissionState.granted;
            permission.serviceResult = PermissionState.granted;
            permission.contactResult = PermissionState.granted;
          }
          final pairing = presenter(
            main: false,
            state: completed(ServerPairingRole.source),
          );
          final activator = _SuccessfulSourceActivator();
          addTearDown(pairing.dispose);
          await show(
            tester,
            gateway.response,
            locale: locale,
            sessionFacade: session,
            sourcePermissions: permission,
            sourceSettings: settings,
            loadReliability: () async => ReliabilityStatus(
              battery: battery,
              autoStartAvailable: true,
              androidSupported: true,
            ),
            sourcePairingPresenter: pairing,
            sourceRoleActivator: activator,
            enrollmentFacade: DeviceEnrollmentFacade(
              session,
              vaultFor: (tokens) => DeviceKeyVault(
                userId: tokens.userId,
                deviceId: tokens.deviceId,
                storage: vaultStorage,
              ),
            ),
          );
          await openSignIn(tester);
          final l10n = AppLocalizations.of(
            tester.element(find.byType(SignInScreen)),
          );
          await tester.enterText(
            find.byType(TextField).first,
            'person@example.test',
          );
          await tester.enterText(find.byType(TextField).last, 'password');
          await tester.tap(find.widgetWithText(FilledButton, l10n.authSignIn));
          await tester.pumpAndSettle();
          await tester.tap(find.text(l10n.roleSourcePhone));
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(FilledButton, l10n.actionContinue),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(FilledButton, l10n.deviceRegisterAction),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            find.text(tr ? 'Kaynak Telefon eklendi' : 'Source Phone added'),
            findsOneWidget,
          );
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(activator.calls, 1);
          expect(
            find.text(
              tr ? 'Kaynak özelliklerini ayarla' : 'Set up Source features',
            ),
            findsOneWidget,
          );
          expect(permission.calls, 0);
          expect(permission.sms, 0);
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Arama izleme' : 'Call monitoring'),
            findsOneWidget,
          );
          if (mode == 'unknown') {
            expect(find.text(tr ? 'İzin ver' : 'Allow'), findsNothing);
            final reads = permission.checked.length;
            await tester.ensureVisible(
              find.text(
                tr ? 'Durumu yeniden kontrol et' : 'Check status again',
              ),
            );
            await tester.tap(
              find.text(
                tr ? 'Durumu yeniden kontrol et' : 'Check status again',
              ),
            );
            await tester.pumpAndSettle();
            expect(permission.checked.length, greaterThan(reads));
            expect(permission.calls, 0);
            expect(permission.sms, 0);
          }
          if (!skip) {
            await tester.ensureVisible(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.tap(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.pumpAndSettle();
            expect(permission.calls, 1);
            if (mode == 'failure') {
              expect(
                find.text(
                  tr
                      ? 'İşlem tamamlanamadı. Tekrar dene.'
                      : 'The action could not be completed. Try again.',
                ),
                findsOneWidget,
              );
              expect(store.value?.deviceId, 'device');
              expect(store.clearCount, 0);
              expect(
                pairing.state.transaction?.state,
                ServerPairingState.completed,
              );
            }
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              tr ? 'SMS görüntüleme ve yanıtlama' : 'SMS viewing and replies',
            ),
            findsOneWidget,
          );
          if (mode == 'unknown') {
            expect(find.text(tr ? 'İzin ver' : 'Allow'), findsNothing);
            final reads = permission.checked.length;
            await tester.ensureVisible(
              find.text(
                tr ? 'Durumu yeniden kontrol et' : 'Check status again',
              ),
            );
            await tester.tap(
              find.text(
                tr ? 'Durumu yeniden kontrol et' : 'Check status again',
              ),
            );
            await tester.pumpAndSettle();
            expect(permission.checked.length, greaterThan(reads));
            expect(permission.calls, 0);
            expect(permission.sms, 0);
          }
          if (!skip) {
            await tester.ensureVisible(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.tap(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.pumpAndSettle();
            expect(permission.sms, 1);
            if (mode == 'failure') {
              expect(
                find.text(
                  tr
                      ? 'İşlem tamamlanamadı. Tekrar dene.'
                      : 'The action could not be completed. Try again.',
                ),
                findsOneWidget,
              );
              expect(store.value?.deviceId, 'device');
              expect(store.clearCount, 0);
              expect(
                pairing.state.transaction?.state,
                ServerPairingState.completed,
              );
            }
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Uygulama bildirimleri' : 'App notifications'),
            findsOneWidget,
          );
          if (!skip) {
            await tester.ensureVisible(
              find.text(tr ? 'Ayarları aç' : 'Open Settings'),
            );
            await tester.tap(find.text(tr ? 'Ayarları aç' : 'Open Settings'));
            await tester.pumpAndSettle();
            expect(permission.notificationSettings, 1);
            permission.states[PermissionKind.appAccess] =
                PermissionState.granted;
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              tr ? 'Çalışma durumu bildirimi' : 'Service status notification',
            ),
            findsOneWidget,
          );
          expect(permission.serviceRequests, 0);
          if (!skip) {
            await tester.ensureVisible(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.tap(find.text(tr ? 'İzin ver' : 'Allow'));
            await tester.pumpAndSettle();
            expect(permission.serviceRequests, 1);
            if (mode == 'failure') {
              expect(
                find.text(
                  tr
                      ? 'İşlem tamamlanamadı. Tekrar dene.'
                      : 'The action could not be completed. Try again.',
                ),
                findsOneWidget,
              );
            }
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Kişi adları' : 'Contact names'),
            findsOneWidget,
          );
          expect(permission.contactRequests, 0);
          if (mode == 'skip') {
            await tester.ensureVisible(find.text(tr ? 'Atla' : 'Skip'));
            await tester.tap(find.text(tr ? 'Atla' : 'Skip'));
          } else {
            if (!skip) {
              await tester.ensureVisible(find.text(tr ? 'İzin ver' : 'Allow'));
              await tester.tap(find.text(tr ? 'İzin ver' : 'Allow'));
              await tester.pumpAndSettle();
              expect(permission.contactRequests, 1);
              if (mode == 'failure') {
                expect(
                  find.text(
                    tr
                        ? 'İşlem tamamlanamadı. Tekrar dene.'
                        : 'The action could not be completed. Try again.',
                  ),
                  findsOneWidget,
                );
              }
            }
            await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
            await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          }
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Pil optimizasyonu' : 'Battery optimization'),
            findsOneWidget,
          );
          expect(settings.batteryRequests, 0);
          if (!skip) {
            await tester.ensureVisible(
              find.text(tr ? 'Ayarları aç' : 'Open Settings'),
            );
            await tester.tap(find.text(tr ? 'Ayarları aç' : 'Open Settings'));
            await tester.pumpAndSettle();
            expect(settings.batteryRequests, 1);
            expect(
              find.text(
                tr
                    ? 'İşlem tamamlanamadı. Tekrar dene.'
                    : 'The action could not be completed. Try again.',
              ),
              findsOneWidget,
            );
            battery = PermissionState.granted;
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pumpAndSettle();
            expect(
              find.text(
                tr
                    ? 'Pil optimizasyonu devre dışı'
                    : 'Battery optimization is off',
              ),
              findsOneWidget,
            );
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Otomatik başlatma' : 'Auto-start'),
            findsOneWidget,
          );
          expect(settings.autoStartRequests, 0);
          expect(
            find.text(
              tr
                  ? 'Otomatik başlatma durumu doğrulanamaz'
                  : 'Auto-start status cannot be verified',
            ),
            findsOneWidget,
          );
          if (!skip) {
            await tester.ensureVisible(
              find.text(tr ? 'Ayarları aç' : 'Open Settings'),
            );
            await tester.tap(find.text(tr ? 'Ayarları aç' : 'Open Settings'));
            await tester.pumpAndSettle();
            expect(settings.autoStartRequests, 1);
            expect(
              find.text(
                tr
                    ? 'İşlem tamamlanamadı. Tekrar dene.'
                    : 'The action could not be completed. Try again.',
              ),
              findsOneWidget,
            );
          }
          await tester.ensureVisible(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(tr ? 'Özellik özeti' : 'Feature summary'),
            findsOneWidget,
          );
          expect(
            find.text(
              tr
                  ? 'Otomatik başlatma durumu doğrulanamaz'
                  : 'Auto-start status cannot be verified',
            ),
            findsOneWidget,
          );
          await tester.ensureVisible(find.text(tr ? 'Tamam' : 'Done'));
          await tester.tap(find.text(tr ? 'Tamam' : 'Done'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              tr
                  ? 'Bazı özellikler ayar gerektiriyor'
                  : 'Some features need setup',
            ),
            findsOneWidget,
          );
          expect(store.value?.deviceId, 'device');
          expect(store.clearCount, 0);
          expect(
            pairing.state.transaction?.state,
            ServerPairingState.completed,
          );
          expect(permission.calls, skip ? 0 : 1);
          expect(permission.sms, skip ? 0 : 1);
          expect(find.text('Home'), findsNothing);
        },
      );
    }
  }

  testWidgets('enrollment submits proof, installs keys, then signs in', (
    tester,
  ) async {
    final gateway = _Gateway(
      {
        'enrollment': {
          'enrollmentToken': 't',
          'enrollmentChallenge': 'Y2hhbGxlbmdl',
        },
      },
      enrollResponse: {
        'accessToken': 'access',
        'refreshToken': 'refresh',
        'userId': 'user',
        'deviceId': 'device',
      },
    );
    final vaultStorage = _KeyStore();
    final store = _Store();
    final session = AccountSessionFacade(gateway: gateway, tokenStore: store);
    await show(
      tester,
      gateway.response,
      sessionFacade: session,
      enrollmentFacade: DeviceEnrollmentFacade(
        session,
        vaultFor: (tokens) => DeviceKeyVault(
          userId: tokens.userId,
          deviceId: tokens.deviceId,
          storage: vaultStorage,
        ),
      ),
    );
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Register this device'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final request = gateway.enrollRequest!;
    expect(request['proofSignature'], isNotEmpty);
    expect(
      await KeyRotationCrypto.verify(
        request['signingPublicKey']! as String,
        CanonicalJson.utf8Bytes({
          'appVersion': request['appVersion'],
          'challenge': 'Y2hhbGxlbmdl',
          'displayName': request['displayName'],
          'encryptionPublicKey': request['encryptionPublicKey'],
          'platform': request['platform'],
          'purpose': 'mirrorline-device-enrollment-v1',
          'role': 'MAIN',
          'signingPublicKey': request['signingPublicKey'],
        }),
        request['proofSignature']! as String,
      ),
      isTrue,
    );
    final record = await DeviceKeyVault(
      userId: 'user',
      deviceId: 'device',
      storage: vaultStorage,
    ).read();
    expect(store.value?.accessToken, 'access');
    expect(store.value?.deviceId, 'device');
    expect(record, isNotNull);
    final key = Map<String, Object?>.from((record!['keys']! as List).single);
    expect(key['signingPublicKey'], request['signingPublicKey']);
    expect(key['encryptionPublicKey'], request['encryptionPublicKey']);
    expect(find.text('Main Phone notifications'), findsOneWidget);
  });

  Future<_MainPermissionGateway> beginMainOnboarding(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    PermissionState requested = PermissionState.granted,
    PermissionState initial = PermissionState.denied,
    PairingFlowPresenter? pairingPresenter,
  }) async {
    final gateway = _Gateway(
      const {
        'enrollment': {
          'enrollmentToken': 'enrollment-token',
          'enrollmentChallenge': 'Y2hhbGxlbmdl',
        },
      },
      enrollResponse: const {
        'accessToken': 'access',
        'refreshToken': 'refresh',
        'userId': 'user',
        'deviceId': 'device',
      },
    );
    final store = _Store();
    final session = AccountSessionFacade(gateway: gateway, tokenStore: store);
    final keyStore = _KeyStore();
    final permission = _MainPermissionGateway()
      ..requestedState = requested
      ..state = initial;
    await show(
      tester,
      gateway.response,
      locale: locale,
      sessionFacade: session,
      mainPermissions: permission,
      mainPairingPresenter: pairingPresenter,
      enrollmentFacade: DeviceEnrollmentFacade(
        session,
        vaultFor: (tokens) => DeviceKeyVault(
          userId: tokens.userId,
          deviceId: tokens.deviceId,
          storage: keyStore,
        ),
      ),
    );
    await openSignIn(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(SignInScreen)));
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(FilledButton, l10n.authSignIn));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.roleMainPhone));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l10n.actionContinue));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, l10n.deviceRegisterAction),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(gateway.enrollRequest?['role'], 'MAIN');
    expect(store.value?.deviceId, 'device');
    return permission;
  }

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    final tr = locale.languageCode == 'tr';
    testWidgets(
      'fresh Main grant reaches ready and Home ${locale.languageCode}',
      (tester) async {
        final permission = await beginMainOnboarding(tester, locale: locale);
        expect(
          find.text(
            tr ? 'Ana Telefon bildirimleri' : 'Main Phone notifications',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(tr ? 'İzin ver' : 'Allow'));
        await tester.pumpAndSettle();
        expect(permission.requests, 1);
        expect(find.text(tr ? 'Devam et' : 'Continue'), findsOneWidget);
        await tester.tap(find.text(tr ? 'Devam et' : 'Continue'));
        await tester.pumpAndSettle();
        expect(
          find.text(tr ? 'Ana Telefon hazır' : 'Main Phone is ready'),
          findsOneWidget,
        );
        await tester.tap(
          find.text(tr ? 'Ana sayfaya devam et' : 'Continue to Home'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(PrimaryAppShell), findsNothing);
        expect(
          permission.checkedKinds,
          everyElement(PermissionKind.notifications),
        );
      },
    );

    testWidgets(
      'fresh Main can skip permission and add Source ${locale.languageCode}',
      (tester) async {
        final pairing = presenter(main: true);
        addTearDown(pairing.dispose);
        final permission = await beginMainOnboarding(
          tester,
          locale: locale,
          pairingPresenter: pairing,
        );
        await tester.tap(find.text(tr ? 'Şimdi değil' : 'Not now'));
        await tester.pumpAndSettle();
        expect(permission.requests, 0);
        expect(
          find.text(tr ? 'Ana Telefon hazır' : 'Main Phone is ready'),
          findsOneWidget,
        );
        await tester.tap(
          find.text(tr ? 'Kaynak Telefon ekle' : 'Add Source Phone'),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(tr ? 'Ana Telefon hazır' : 'Main Phone is ready'),
          findsNothing,
        );
        expect(find.byType(MainPairingRoute), findsOneWidget);
        expect(
          permission.checkedKinds,
          everyElement(PermissionKind.notifications),
        );
      },
    );
  }

  for (final entry in <PermissionState, PermissionPresentation>{
    PermissionState.granted: PermissionPresentation.granted,
    PermissionState.permanentlyDenied: PermissionPresentation.permanentlyDenied,
    PermissionState.unknown: PermissionPresentation.unavailable,
    PermissionState.unavailable: PermissionPresentation.unavailable,
  }.entries) {
    testWidgets('Main displays existing ${entry.key} truthfully', (
      tester,
    ) async {
      final permission = await beginMainOnboarding(tester, initial: entry.key);
      final screen = tester.widget<MainNotificationPermissionScreen>(
        find.byType(MainNotificationPermissionScreen),
      );
      expect(screen.state, entry.value);
      expect(permission.requests, 0);
      expect(find.text('Allow'), findsNothing);
      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Main Phone is ready'), findsOneWidget);
    });
  }

  testWidgets('Main denied permission remains optional', (tester) async {
    final permission = await beginMainOnboarding(
      tester,
      requested: PermissionState.denied,
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(permission.requests, 1);
    expect(
      find.text('Notifications are off. You can continue using the app.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Main Phone is ready'), findsOneWidget);
  });

  testWidgets('Main settings return refreshes permanently denied permission', (
    tester,
  ) async {
    final permission = await beginMainOnboarding(
      tester,
      requested: PermissionState.permanentlyDenied,
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(permission.settingsOpens, 1);
    permission.state = PermissionState.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Main Phone is ready'), findsOneWidget);
  });

  testWidgets('failed enrollment stays on safe retry screen', (tester) async {
    final gateway = _Gateway({
      'enrollment': {
        'enrollmentToken': 't',
        'enrollmentChallenge': 'Y2hhbGxlbmdl',
      },
    }, enrollFails: true);
    await show(tester, gateway.response, gateway: gateway);
    await openSignIn(tester);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Source Phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Register this device'));
    await tester.pumpAndSettle();

    expect(gateway.enrollRequest, isNotNull);
    expect(
      find.text('This device could not be registered. Try again.'),
      findsOneWidget,
    );
    expect(find.byType(PrimaryAppShell), findsOneWidget);
  });

  testWidgets(
    'authenticated user can inspect sessions and SS10 then logout securely',
    (tester) async {
      final gateway = _Gateway(
        {
          'tokens': {
            'accessToken': 'a',
            'refreshToken': 'r',
            'userId': 'u',
            'deviceId': 'd',
          },
        },
        sessionsResponse: [
          {
            'sessionId': 'session-1',
            'deviceId': 'd',
            'issuedAt': '2026-11-24T00:00:00Z',
            'lastUsedAt': '2026-11-24T01:00:00Z',
            'expiresAt': '2026-12-24T00:00:00Z',
            'status': 'ACTIVE',
          },
        ],
      );
      final store = _Store();
      final lifecycle = KeyLifecycleController(const _LifecycleActions());
      addTearDown(lifecycle.dispose);
      await show(
        tester,
        gateway.response,
        gateway: gateway,
        store: store,
        lifecycleController: lifecycle,
      );

      await openSignIn(tester);
      await tester.enterText(find.byType(TextField).at(0), 'a@b.c');
      await tester.enterText(find.byType(TextField).at(1), 'password');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.byTooltip('Security'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Active sessions'));
      await tester.pumpAndSettle();
      expect(gateway.sessionRequests, 1);
      expect(find.text('Main phone'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Keys and sync security'));
      await tester.pumpAndSettle();
      expect(find.text('Active key version 10'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(gateway.logoutRequests, 1);
      expect(store.value, isNull);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Create account'),
        findsOneWidget,
      );
      expect(find.byTooltip('Security'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsWidgets);
    },
  );
  testWidgets('unverified sign-in opens status and returns to retained form', (
    tester,
  ) async {
    final gateway = _LoginFailureGateway('AUTH_FORBIDDEN');
    final store = _Store();
    await show(tester, const {}, gateway: gateway, store: store);
    await openSignIn(tester);
    final l = AppLocalizations.of(tester.element(find.byType(SignInScreen)));
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'Password123!');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    gateway.fail();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, l.verifyTitle));
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.text(l.verifyBody('person@example.test')), findsOneWidget);
    expect(find.text(l.verifyExpired), findsOneWidget);
    expect(find.text(l.verifyResend), findsOneWidget);
    await tester.tap(find.text(l.authSignIn));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'person@example.test',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Password123!',
    );
    expect(store.value, isNull);
  });

  for (final locale in [const Locale('en'), const Locale('tr')]) {
    testWidgets('changed email returns to sign in ${locale.languageCode}', (
      tester,
    ) async {
      final gateway = _LoginFailureGateway('AUTH_FORBIDDEN');
      final store = _Store();
      await show(
        tester,
        const {},
        gateway: gateway,
        store: store,
        locale: locale,
      );
      await openSignIn(tester);
      final l = AppLocalizations.of(tester.element(find.byType(SignInScreen)));
      await tester.enterText(find.byType(TextField).first, 'old@example.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      gateway.fail();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, l.verifyTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.verifyChangeEmail));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'new@example.com');
      await tester.tap(
        find.text(locale.languageCode == 'tr' ? 'Kaydet' : 'Save'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.authSignIn));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'new@example.com',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'Password123!',
      );
      expect(gateway.calls, 1);
      expect(store.value, isNull);
    });
    testWidgets(
      'verification required production sign-in ${locale.languageCode}',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final gateway = _LoginFailureGateway('AUTH_FORBIDDEN');
        final store = _Store();
        await show(
          tester,
          const {},
          gateway: gateway,
          store: store,
          locale: locale,
        );
        await openSignIn(tester);
        final l = AppLocalizations.of(
          tester.element(find.byType(SignInScreen)),
        );
        await tester.enterText(
          find.byType(TextField).first,
          'person@example.test',
        );
        await tester.enterText(find.byType(TextField).last, 'Password123!');
        final stale = tester.widget<SignInScreen>(find.byType(SignInScreen));
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        stale.onSubmit('duplicate@example.test', 'Password123!');
        expect(gateway.calls, 1);
        gateway.fail();
        await tester.pumpAndSettle();
        expect(find.text(l.authVerificationRequired), findsOneWidget);
        expect(find.text(l.authWrongCredentials), findsNothing);
        expect(store.value, isNull);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'person@example.test',
        );
        expect(
          tester
              .widget<TextField>(find.byType(TextField).last)
              .controller!
              .text,
          'Password123!',
        );
        final action = find.widgetWithText(TextButton, l.accountActionCode);
        expect(action, findsOneWidget);
        expect(
          tester.getSemantics(action),
          matchesSemantics(
            label: l.accountActionCode,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            isFocusable: true,
            hasFocusAction: true,
          ),
        );
        expect(
          tester.getTopLeft(find.text(l.authVerificationRequired)).dy,
          greaterThan(tester.getTopLeft(find.byType(TextField).last).dy),
        );
        semantics.dispose();
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.byType(AccountActionScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.text(l.authVerificationRequired), findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).last)
              .controller!
              .text,
          'Password123!',
        );
        await tester.tap(find.widgetWithText(TextButton, l.accountActionCode));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'verification-code');
        await tester.tap(
          find.widgetWithText(FilledButton, l.accountActionConfirmVerify),
        );
        await tester.pumpAndSettle();
        expect(gateway.verifiedToken, 'verification-code');
        await tester.tap(find.widgetWithText(FilledButton, l.accountActionOk));
        await tester.pumpAndSettle();
        expect(find.byType(PrimaryAppShell), findsOneWidget);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.text(l.authVerificationRequired), findsNothing);
        expect(store.value, isNull);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'person@example.test',
        );
        expect(
          tester
              .widget<TextField>(find.byType(TextField).last)
              .controller!
              .text,
          'Password123!',
        );
      },
    );
    testWidgets(
      'other forbidden sign-in stays generic ${locale.languageCode}',
      (tester) async {
        final gateway = _LoginFailureGateway('OTHER_FORBIDDEN');
        await show(tester, const {}, gateway: gateway, locale: locale);
        await openSignIn(tester);
        final l = AppLocalizations.of(
          tester.element(find.byType(SignInScreen)),
        );
        await tester.enterText(
          find.byType(TextField).first,
          'person@example.test',
        );
        await tester.enterText(find.byType(TextField).last, 'Password123!');
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        gateway.fail();
        await tester.pumpAndSettle();
        expect(find.text(l.authVerificationRequired), findsNothing);
        expect(find.text(l.accountActionCode), findsNothing);
      },
    );
  }
}
