import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/features/account/ui/forgot_password_route.dart';
import 'package:mirrorline/features/account/ui/terms_document_screen.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/device_enrollment_controller.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/features/pairing/ui/source_self_unpair_route.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';
import 'package:mirrorline/features/home/ui/source_status_route.dart';
import 'package:mirrorline/features/home/ui/source_privacy_overview_screen.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/permissions/ui/source_permission_onboarding_route.dart';
import 'package:mirrorline/features/permissions/ui/main_notification_onboarding_route.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/language_settings_route.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/features/settings/ui/reliability_settings_route.dart';
import 'package:mirrorline/features/settings/ui/passive_diagnostics_route.dart';
import 'package:mirrorline/features/settings/ui/release_information_route.dart';
import 'package:mirrorline/features/settings/ui/watched_apps_screen.dart';
import 'package:mirrorline/features/settings/ui/foreground_notification_relay_route.dart';
import 'package:mirrorline/features/sync/ui/relay_test_route.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Primary launch composition: account UI talks only to its UI-service.
class PrimaryAppShell extends ConsumerStatefulWidget {
  const PrimaryAppShell({this.remoteSignOutUnconfirmed = false, super.key});
  final bool remoteSignOutUnconfirmed;
  @override
  ConsumerState<PrimaryAppShell> createState() => PrimaryAppShellState();
}

/// Allows the app's link coordinator to observe whichever signed-out shell
/// is mounted, including a new shell created after logout.
class PrimaryShellNavigationScope extends InheritedWidget {
  const PrimaryShellNavigationScope({
    required this.onChanged,
    required super.child,
    super.key,
  });

  final ValueChanged<PrimaryAppShellState> onChanged;

  static PrimaryShellNavigationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrimaryShellNavigationScope>();

  @override
  bool updateShouldNotify(PrimaryShellNavigationScope oldWidget) =>
      onChanged != oldWidget.onChanged;
}

class PrimaryAppShellState extends ConsumerState<PrimaryAppShell> {
  var _request = AccountRequestState.idle;
  bool _unavailableFailure = false;
  bool _verificationRequired = false;
  bool _deviceRevoked = false;
  bool _accountRouteOpen = false;
  String? _updatedSignInEmail;
  int _signInEmailRevision = 0;
  _AccountRoute _currentRoute = _AccountRoute.welcome;
  int _routeVisit = 0;
  _AccountRoute get _route => _currentRoute;
  set _route(_AccountRoute value) {
    if (_currentRoute != value) _routeVisit++;
    _currentRoute = value;
  }

  DeviceEnrollmentChallenge? _challenge;
  PhoneRole? _role;
  bool _returningSource = false;

  /// Only the signed-out entry flow may return to sign-in after an account
  /// action. Never replace a different active account or device enrollment.
  bool get canReturnToSignIn =>
      _route == _AccountRoute.welcome || _route == _AccountRoute.signIn;

  bool get accountNavigationBusy =>
      _route == _AccountRoute.sourceActivating ||
      (_request == AccountRequestState.submitting &&
          (_route == _AccountRoute.signIn ||
              _route == _AccountRoute.registerDevice));

  void returnToSignInAfterAccountAction() {
    if (!mounted || !canReturnToSignIn) return;
    setState(() {
      _request = AccountRequestState.idle;
      _unavailableFailure = false;
      _verificationRequired = false;
      _deviceRevoked = false;
      _route = _AccountRoute.signIn;
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.remoteSignOutUnconfirmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approvedText(
                context,
                'Bu telefondaki oturum kapatıldı; sunucudaki çıkış doğrulanamadı.',
                'Signed out on this phone; server sign-out could not be confirmed.',
              ),
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      });
    }
  }

  Future<void> _login(
    String email,
    String password,
    int visit, {
    bool reenroll = false,
  }) async {
    if (!mounted ||
        visit != _routeVisit ||
        _route != _AccountRoute.signIn ||
        ModalRoute.of(context)?.isCurrent == false ||
        _accountRouteOpen ||
        _request == AccountRequestState.submitting) {
      return;
    }
    setState(() {
      _request = AccountRequestState.submitting;
      _unavailableFailure = false;
      _verificationRequired = false;
      _deviceRevoked = false;
    });
    try {
      final controller = ref.read(accountControllerProvider);
      final credentials = AccountCredentials(email: email, password: password);
      final result = reenroll
          ? await controller.loginForRevokedDeviceEnrollment(credentials)
          : await controller.login(credentials);
      if (!mounted ||
          visit != _routeVisit ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      switch (result) {
        case AccountSuccess<LoginOutcome>(
          value: AuthenticatedLogin(tokens: final tokens),
        ):
          final role = await ref
              .read(accountControllerProvider)
              .authenticatedDeviceRole(tokens.deviceId);
          if (!mounted ||
              visit != _routeVisit ||
              ModalRoute.of(context)?.isCurrent == false) {
            return;
          }
          if (role == 'MAIN') {
            _showAuthenticatedHome();
          } else if (role == 'SOURCE') {
            setState(() {
              _returningSource = true;
              _route = _AccountRoute.sourceStatus;
            });
          } else {
            setState(() {
              _request = AccountRequestState.failed;
              _unavailableFailure = true;
            });
          }
        case AccountSuccess<LoginOutcome>(
          value: EnrollmentRequiredLogin(challenge: final challenge),
        ):
          setState(() {
            _challenge = challenge;
            _role = null;
            _request = AccountRequestState.idle;
            _route = _AccountRoute.chooseRole;
          });
        case AccountFailureResult<LoginOutcome>(failure: final failure):
          setState(() {
            _request = failure.code == AccountFailureCode.network
                ? AccountRequestState.offline
                : AccountRequestState.failed;
            _verificationRequired =
                failure.code == AccountFailureCode.emailVerificationRequired;
            _deviceRevoked =
                !reenroll && failure.code == AccountFailureCode.deviceRevoked;
            _unavailableFailure =
                failure.code != AccountFailureCode.invalidCredentials &&
                !_verificationRequired;
          });
      }
    } catch (_) {
      if (mounted &&
          visit == _routeVisit &&
          ModalRoute.of(context)?.isCurrent != false) {
        setState(() {
          _request = AccountRequestState.failed;
          _unavailableFailure = true;
        });
      }
    }
  }

  void _showAuthenticatedHome({bool openPairing = false}) {
    ref.invalidate(notificationFacadeProvider);
    ref.invalidate(homeFeedPaginatedProvider);
    final navigator = Navigator.of(context);
    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => const AuthenticatedAppShell()),
    );
    if (openPairing) {
      navigator.push(
        MaterialPageRoute(builder: (_) => const MainPairingRoute()),
      );
    }
    PrimaryShellNavigationScope.maybeOf(context)?.onChanged(this);
  }

  Future<void> _openAccountRoute(
    Widget page,
    _AccountRoute origin,
    int visit,
  ) async {
    if (!mounted ||
        visit != _routeVisit ||
        _route != origin ||
        ModalRoute.of(context)?.isCurrent == false ||
        _request == AccountRequestState.submitting ||
        _accountRouteOpen) {
      return;
    }
    _accountRouteOpen = true;
    try {
      final result = await Navigator.of(
        context,
      ).push(MaterialPageRoute<Object>(builder: (_) => page));
      if (mounted &&
          (result == true || result is String) &&
          _route == origin &&
          visit == _routeVisit) {
        setState(() {
          if (result is String) {
            _updatedSignInEmail = result;
            _signInEmailRevision++;
          }
          _request = AccountRequestState.idle;
          _unavailableFailure = false;
          _verificationRequired = false;
          _route = _AccountRoute.signIn;
        });
      }
    } finally {
      _accountRouteOpen = false;
    }
  }

  void _showSignIn(int visit) {
    if (!mounted ||
        visit != _routeVisit ||
        _route != _AccountRoute.welcome ||
        _accountRouteOpen ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    setState(() => _route = _AccountRoute.signIn);
  }

  void _showWelcome(int visit) {
    if (!mounted ||
        visit != _routeVisit ||
        _route != _AccountRoute.signIn ||
        _accountRouteOpen ||
        _request == AccountRequestState.submitting ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    setState(() {
      _request = AccountRequestState.idle;
      _unavailableFailure = false;
      _verificationRequired = false;
      _deviceRevoked = false;
      _route = _AccountRoute.welcome;
    });
  }

  Widget _signInScreen(int visit) => SignInScreen(
    viewModel: SignInViewModel(
      email: _updatedSignInEmail ?? '',
      emailRevision: _signInEmailRevision,
      state: _request,
      unavailableFailure: _unavailableFailure,
      verificationRequired: _verificationRequired,
      deviceRevoked: _deviceRevoked,
    ),
    onReenroll: (email, password) =>
        _login(email, password, visit, reenroll: true),
    onSubmit: (email, password) => _login(email, password, visit),
    onOpenVerification: (email, password) => _openAccountRoute(
      _CreateAccountRoute(
        initialCredentials: AccountCredentials(
          email: email.trim(),
          password: password,
        ),
      ),
      _AccountRoute.signIn,
      visit,
    ),
    onEnterVerificationCode: () async {
      if (!mounted ||
          visit != _routeVisit ||
          _route != _AccountRoute.signIn ||
          !_verificationRequired ||
          _accountRouteOpen ||
          _request == AccountRequestState.submitting ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      _accountRouteOpen = true;
      try {
        final completed = await openManualAccountAction(
          context,
          AccountActionKind.verifyEmail,
          popOnComplete: false,
        );
        if (completed &&
            mounted &&
            visit == _routeVisit &&
            _route == _AccountRoute.signIn &&
            ModalRoute.of(context)?.isCurrent != false) {
          setState(() {
            _request = AccountRequestState.idle;
            _verificationRequired = false;
          });
        }
      } finally {
        _accountRouteOpen = false;
      }
    },
    onForgotPassword: () => _openAccountRoute(
      const ForgotPasswordRoute(),
      _AccountRoute.signIn,
      visit,
    ),
    onCreateAccount: () => _openAccountRoute(
      const _CreateAccountRoute(),
      _AccountRoute.signIn,
      visit,
    ),
    onBack: () => _showWelcome(visit),
  );

  void _openSourceUnpair() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => SourceSelfUnpairRoute(
          onSignIn: () => Navigator.of(routeContext).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const PrimaryAppShell()),
            (_) => false,
          ),
        ),
      ),
    );
  }

  void _selectRole(PhoneRole role) => setState(() {
    _role = role;
    _route = _AccountRoute.confirmRole;
  });

  Future<void> _enroll() async {
    final challenge = _challenge;
    final role = _role;
    if (challenge == null || role == null) return;
    setState(() => _request = AccountRequestState.submitting);
    try {
      final result = await ref
          .read(deviceEnrollmentControllerProvider)
          .enroll(
            challenge: challenge,
            role: role == PhoneRole.main
                ? DeviceEnrollmentRole.main
                : DeviceEnrollmentRole.source,
            displayName: 'Android phone',
          );
      if (!mounted) return;
      if (result is AccountSuccess<void>) {
        if (role == PhoneRole.main) {
          setState(() => _route = _AccountRoute.mainPermissions);
        } else {
          setState(() {
            _returningSource = false;
            _route = _AccountRoute.sourcePairing;
          });
        }
      } else {
        setState(() => _request = AccountRequestState.failed);
      }
    } catch (_) {
      if (mounted) setState(() => _request = AccountRequestState.failed);
    }
  }

  Future<void> _activateSource() async {
    if (_route == _AccountRoute.sourceActivating) return;
    setState(() => _route = _AccountRoute.sourceActivating);
    final visit = _routeVisit;
    SourceRoleActivationResult result;
    try {
      result = await ref
          .read(sourceRoleActivationControllerProvider)
          .activate();
    } catch (_) {
      result = SourceRoleActivationResult.unavailable;
    }
    if (!mounted ||
        _route != _AccountRoute.sourceActivating ||
        visit != _routeVisit) {
      return;
    }
    setState(() {
      _route = result == SourceRoleActivationResult.activated
          ? (_returningSource
                ? _AccountRoute.sourceStatus
                : _AccountRoute.sourcePermissions)
          : _AccountRoute.sourceActivationFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    PrimaryShellNavigationScope.maybeOf(context)?.onChanged(this);
    final role = _role;
    final visit = _routeVisit;
    return switch (_route) {
      _AccountRoute.welcome => WelcomeScreen(
        onSignIn: () => _showSignIn(visit),
        onCreateAccount: () => _openAccountRoute(
          const _CreateAccountRoute(),
          _AccountRoute.welcome,
          visit,
        ),
      ),
      _AccountRoute.signIn => PopScope(
        canPop: _request == AccountRequestState.submitting,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _showWelcome(visit);
        },
        child: _signInScreen(visit),
      ),
      _AccountRoute.chooseRole => ChooseRoleScreen(onSelect: _selectRole),
      _AccountRoute.confirmRole when role != null => ConfirmRoleScreen(
        role: role,
        onConfirm: () => setState(() => _route = _AccountRoute.registerDevice),
        onBack: () => setState(() => _route = _AccountRoute.chooseRole),
      ),
      _AccountRoute.registerDevice when role != null => RegisterDeviceScreen(
        state: _request,
        onRegister: _enroll,
      ),
      _AccountRoute.mainPermissions => MainNotificationOnboardingRoute(
        onContinue: () => setState(() => _route = _AccountRoute.mainReady),
      ),
      _AccountRoute.mainReady => PopScope(
        canPop: false,
        child: ApprovedPage(
          title: approvedText(
            context,
            'Ana Telefon hazır',
            'Main Phone is ready',
          ),
          children: [
            Text(
              approvedText(
                context,
                'İlk Kaynak Telefonunu ekle.',
                'Add your first Source Phone.',
              ),
            ),
            ApprovedAction(
              label: approvedText(
                context,
                'Kaynak Telefon ekle',
                'Add Source Phone',
              ),
              onPressed: () => _showAuthenticatedHome(openPairing: true),
            ),
            TextButton(
              onPressed: _showAuthenticatedHome,
              child: Text(
                approvedText(
                  context,
                  'Ana sayfaya devam et',
                  'Continue to Home',
                ),
              ),
            ),
          ],
        ),
      ),
      _AccountRoute.sourcePairing => _SourceEnrollmentPairingRoute(
        onRemoveConnection: _openSourceUnpair,
        onExit: () => setState(
          () => _route = _returningSource
              ? _AccountRoute.sourceStatus
              : _AccountRoute.signIn,
        ),
        onCompleted: _activateSource,
      ),
      _AccountRoute.sourcePermissions => SourcePermissionOnboardingRoute(
        onCompleted: () => setState(() => _route = _AccountRoute.sourceStatus),
      ),
      _AccountRoute.sourceActivating => Scaffold(
        body: Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  semanticsLabel: approvedText(
                    context,
                    'Kaynak hazırlanıyor',
                    'Preparing Source',
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  approvedText(
                    context,
                    'Kaynak hazırlanıyor…',
                    'Preparing Source…',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      _AccountRoute.sourceActivationFailed => ApprovedPage(
        title: approvedText(
          context,
          'Kaynak etkinleştirme kullanılamıyor',
          'Source activation unavailable',
        ),
        children: [
          Text(
            approvedText(
              context,
              'Eşleştirme tamamlandı, ancak bu telefonda Kaynak modu başlatılamadı.',
              'Pairing completed, but this phone could not start Source mode.',
            ),
          ),
          ApprovedAction(
            label: approvedText(context, 'Yeniden dene', 'Try again'),
            onPressed: _activateSource,
          ),
          TextButton(
            onPressed: () =>
                setState(() => _route = _AccountRoute.sourcePairing),
            child: Text(
              approvedText(context, 'Eşleştirmeye dön', 'Back to pairing'),
            ),
          ),
        ],
      ),
      _AccountRoute.sourceStatus => SourceStatusRoute(
        onRemoveConnection: _openSourceUnpair,
        onSignOut: () => openSignOut(context, SettingsRole.source),
        onSettings: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (settingsContext) => RoleSettingsScreen(
              role: SettingsRole.source,
              availableDestinations: const {
                SettingsDestination.mainInformation,
                SettingsDestination.selectedApps,
                SettingsDestination.sourcePrivacy,
                SettingsDestination.permissions,
                SettingsDestination.reliability,
                SettingsDestination.history,
                SettingsDestination.security,
                SettingsDestination.language,
                SettingsDestination.updates,
                SettingsDestination.diagnostics,
                SettingsDestination.signOut,
              },
              onBack: () => Navigator.of(settingsContext).pop(),
              onOpen: (destination) {
                switch (destination) {
                  case SettingsDestination.mainInformation:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SourceMainInformationRoute(
                          onRemoveConnection: _openSourceUnpair,
                        ),
                      ),
                    );
                  case SettingsDestination.selectedApps:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WatchedAppsScreen(),
                      ),
                    );
                  case SettingsDestination.sourcePrivacy:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (privacyContext) => SourcePrivacyOverviewScreen(
                          onBack: () => Navigator.of(privacyContext).pop(),
                          onForegroundRelay: () =>
                              Navigator.of(privacyContext).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const ForegroundNotificationRelayRoute(),
                                ),
                              ),
                          onApps: () => Navigator.of(privacyContext).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const WatchedAppsScreen(),
                            ),
                          ),
                        ),
                      ),
                    );
                  case SettingsDestination.permissions:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const RolePermissionsRoute(isMain: false),
                      ),
                    );
                  case SettingsDestination.reliability:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReliabilitySettingsRoute(),
                      ),
                    );
                  case SettingsDestination.signOut:
                    openSignOut(settingsContext, SettingsRole.source);
                  case SettingsDestination.security:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const KeyLifecycleRoute(),
                      ),
                    );
                  case SettingsDestination.history:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const HistorySettingsRoute(),
                      ),
                    );
                  case SettingsDestination.language:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LanguageSettingsRoute(),
                      ),
                    );
                  case SettingsDestination.updates:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReleaseInformationRoute(),
                      ),
                    );
                  case SettingsDestination.diagnostics:
                    Navigator.of(settingsContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PassiveDiagnosticsRoute(
                          role: SettingsRole.source,
                        ),
                      ),
                    );
                  default:
                    break;
                }
              },
            ),
          ),
        ),
        onPermissions: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const RolePermissionsRoute(isMain: false),
          ),
        ),
        onPairing: () => setState(() => _route = _AccountRoute.sourcePairing),
        onRelayTest: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const RelayTestRoute())),
      ),
      _ => ApprovedPage(
        title: AppLocalizations.of(context).authSignIn,
        children: [
          Text(AppLocalizations.of(context).authSignInUnavailable),
          ApprovedAction(
            label: AppLocalizations.of(context).actionBack,
            onPressed: () {
              if (!mounted ||
                  visit != _routeVisit ||
                  ModalRoute.of(context)?.isCurrent == false) {
                return;
              }
              setState(() {
                _request = AccountRequestState.idle;
                _unavailableFailure = false;
                _verificationRequired = false;
                _route = _AccountRoute.welcome;
              });
            },
          ),
        ],
      ),
    };
  }
}

enum _AccountRoute {
  welcome,
  signIn,
  chooseRole,
  confirmRole,
  registerDevice,
  mainPermissions,
  mainReady,
  sourcePairing,
  sourceActivating,
  sourcePermissions,
  sourceActivationFailed,
  sourceStatus,
}

class _SourceEnrollmentPairingRoute extends ConsumerWidget {
  const _SourceEnrollmentPairingRoute({
    required this.onRemoveConnection,
    required this.onExit,
    required this.onCompleted,
  });

  final VoidCallback onExit;
  final VoidCallback onRemoveConnection;
  final Future<void> Function() onCompleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presenter = ref.watch(sourceEnrollmentPairingPresenterProvider);
    return presenter.when(
      loading: () => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) onExit();
        },
        child: const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (_, _) => _unavailable(context, ref),
      data: (value) => value == null
          ? _unavailable(context, ref)
          : ApprovedPairingFlow(
              presenter: value,
              onRemoveConnection: onRemoveConnection,
              onExit: onExit,
              onCompleted: () {
                // The parent owns typed activation state and handles all
                // failures after this server-verified completion.
                unawaited(onCompleted());
              },
              onManageDevices: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AccountDevicesRoute()),
              ),
            ),
    );
  }

  Widget _unavailable(BuildContext context, WidgetRef ref) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onExit();
    },
    child: ApprovedPage(
      title: approvedText(
        context,
        'Eşleştirme kullanılamıyor',
        'Pairing unavailable',
      ),
      onBack: onExit,
      children: [
        ApprovedAction(
          label: approvedText(context, 'Yeniden dene', 'Retry'),
          onPressed: () => retryPairingPresenter(ref, isMain: false),
        ),
      ],
    ),
  );
}

class _CreateAccountRoute extends ConsumerStatefulWidget {
  const _CreateAccountRoute({this.initialCredentials});

  final AccountCredentials? initialCredentials;

  @override
  ConsumerState<_CreateAccountRoute> createState() =>
      _CreateAccountRouteState();
}

class _CreateAccountRouteState extends ConsumerState<_CreateAccountRoute> {
  var _state = AccountRequestState.idle;
  bool _passwordMismatch = false;
  bool _termsRequired = false;
  AccountCredentials? _verificationCredentials;
  VerificationState _verificationState = VerificationState.pending;
  DateTime? _cooldownUntil;
  Timer? _cooldownTimer;
  bool _verificationBusy = false;
  bool _changingEmail = false;
  String? _changedEmail;
  ChangeEmailPresentation _changeEmailState = ChangeEmailPresentation.idle;

  @override
  void initState() {
    super.initState();
    _verificationCredentials = widget.initialCredentials;
    if (_verificationCredentials != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _verificationCredentials != null) _checkVerification();
      });
    }
  }

  int get _cooldownSeconds {
    final remaining =
        _cooldownUntil?.difference(DateTime.now()).inMilliseconds ?? 0;
    return remaining <= 0 ? 0 : (remaining / 1000).ceil();
  }

  void _setCooldown(int seconds) {
    _cooldownTimer?.cancel();
    _cooldownUntil = seconds > 0
        ? DateTime.now().add(Duration(seconds: seconds))
        : null;
    if (seconds > 0) {
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          if (_cooldownSeconds == 0) {
            timer.cancel();
            if (_verificationState == VerificationState.cooldown) {
              _verificationState = VerificationState.pending;
            }
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _verificationCredentials = null;
    super.dispose();
  }

  Future<void> _checkVerification() async {
    final credentials = _verificationCredentials;
    if (credentials == null || _verificationBusy) return;
    setState(() {
      _verificationBusy = true;
      _verificationState = VerificationState.checking;
    });
    final result = await ref
        .read(accountControllerProvider)
        .verificationStatus(credentials);
    if (!mounted || !identical(_verificationCredentials, credentials)) return;
    setState(() {
      _verificationBusy = false;
      if (result case AccountSuccess<EmailVerificationStatus>(
        value: final value,
      )) {
        _setCooldown(value.retryAfterSeconds);
        _verificationState = value.verified
            ? VerificationState.verified
            : value.expired
            ? VerificationState.expired
            : value.retryAfterSeconds > 0
            ? VerificationState.cooldown
            : VerificationState.pending;
      } else {
        _verificationState = VerificationState.checkFailed;
      }
    });
  }

  Future<void> _resendVerification() async {
    final credentials = _verificationCredentials;
    if (credentials == null || _verificationBusy || _cooldownSeconds > 0) {
      return;
    }
    setState(() {
      _verificationBusy = true;
      _verificationState = VerificationState.checking;
    });
    final result = await ref
        .read(accountControllerProvider)
        .resendVerification(credentials);
    if (!mounted || !identical(_verificationCredentials, credentials)) return;
    setState(() {
      _verificationBusy = false;
      if (result case AccountSuccess<EmailVerificationResend>(
        value: final value,
      )) {
        _setCooldown(value.retryAfterSeconds);
        _verificationState = value.sent
            ? VerificationState.sent
            : value.retryAfterSeconds > 0
            ? VerificationState.cooldown
            : VerificationState.verified;
      } else {
        _verificationState = VerificationState.resendFailed;
      }
    });
  }

  Future<void> _changeRegistrationEmail(String email) async {
    final credentials = _verificationCredentials;
    if (credentials == null ||
        _changeEmailState == ChangeEmailPresentation.submitting) {
      return;
    }
    setState(() => _changeEmailState = ChangeEmailPresentation.submitting);
    try {
      final result = await ref
          .read(accountControllerProvider)
          .changeRegistrationEmail(credentials, email);
      if (!mounted || !identical(_verificationCredentials, credentials)) return;
      if (result case AccountSuccess<String>(value: final newEmail)) {
        setState(() {
          _verificationCredentials = AccountCredentials(
            email: newEmail,
            password: credentials.password,
          );
          _changedEmail = newEmail;
          _setCooldown(0);
          _verificationState = VerificationState.pending;
          _changingEmail = false;
          _changeEmailState = ChangeEmailPresentation.idle;
        });
        await _checkVerification();
      } else {
        final failure = (result as AccountFailureResult<String>).failure.code;
        setState(
          () => _changeEmailState = switch (failure) {
            AccountFailureCode.validation => ChangeEmailPresentation.invalid,
            AccountFailureCode.emailAlreadyExists =>
              ChangeEmailPresentation.alreadyUsed,
            AccountFailureCode.network => ChangeEmailPresentation.offline,
            _ => ChangeEmailPresentation.failed,
          },
        );
      }
    } catch (_) {
      if (mounted && identical(_verificationCredentials, credentials)) {
        setState(() => _changeEmailState = ChangeEmailPresentation.failed);
      }
    }
  }

  Future<void> _submit(
    String email,
    String password,
    String confirmation,
    bool termsAccepted,
  ) async {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        _state == AccountRequestState.submitting ||
        _state == AccountRequestState.success) {
      return;
    }
    setState(() {
      _passwordMismatch = password != confirmation;
      _termsRequired = !termsAccepted;
      _state = _passwordMismatch || _termsRequired
          ? AccountRequestState.idle
          : AccountRequestState.submitting;
    });
    if (_passwordMismatch || _termsRequired) return;
    try {
      final result = await ref
          .read(accountControllerProvider)
          .register(AccountCredentials(email: email, password: password));
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        setState(() {
          _state = switch (result) {
            AccountSuccess<AccountRegistration>() =>
              AccountRequestState.success,
            AccountFailureResult<AccountRegistration>(
              failure: AccountFailure(code: AccountFailureCode.network),
            ) =>
              AccountRequestState.offline,
            _ => AccountRequestState.failed,
          };
          if (_state == AccountRequestState.success) {
            _verificationCredentials = AccountCredentials(
              email: email.trim(),
              password: password,
            );
            _verificationState = VerificationState.pending;
          }
        });
        if (_verificationCredentials != null) _checkVerification();
      }
    } catch (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        setState(() => _state = AccountRequestState.failed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final credentials = _verificationCredentials;
    if (credentials != null) {
      if (_changingEmail) {
        void goBack() => setState(() {
          _changingEmail = false;
          _changeEmailState = ChangeEmailPresentation.idle;
        });
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop &&
                _changeEmailState != ChangeEmailPresentation.submitting) {
              goBack();
            }
          },
          child: ChangeRegistrationEmailScreen(
            email: credentials.email,
            state: _changeEmailState,
            onSubmit: _changeRegistrationEmail,
            onBack: goBack,
          ),
        );
      }
      return VerifyEmailScreen(
        email: credentials.email,
        state: _verificationState,
        cooldownSeconds: _cooldownSeconds,
        onCheckAgain: _checkVerification,
        onResend: _resendVerification,
        onChangeEmail:
            _verificationBusy ||
                _verificationState == VerificationState.verified
            ? null
            : () => setState(() => _changingEmail = true),
        onEnterCode: _verificationBusy
            ? null
            : () async {
                final completed = await openManualAccountAction(
                  context,
                  AccountActionKind.verifyEmail,
                  popOnComplete: false,
                );
                if (completed &&
                    mounted &&
                    identical(_verificationCredentials, credentials) &&
                    ModalRoute.of(this.context)?.isCurrent != false) {
                  setState(() {
                    _setCooldown(0);
                    _verificationState = VerificationState.verified;
                  });
                }
              },
        onSignOut: () {
          _verificationCredentials = null;
          Navigator.of(context).pop(_changedEmail ?? true);
        },
        exitLabel: AppLocalizations.of(context).authSignIn,
      );
    }
    return CreateAccountScreen(
      viewModel: CreateAccountViewModel(
        state: _state,
        confirmPasswordError: _passwordMismatch
            ? AppLocalizations.of(context).authPasswordMismatch
            : null,
        termsError: _termsRequired
            ? AppLocalizations.of(context).authTermsRequired
            : null,
      ),
      onSubmit: _submit,
      onOpenTerms: () {
        if (!mounted ||
            ModalRoute.of(context)?.isCurrent == false ||
            _state == AccountRequestState.submitting) {
          return;
        }
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const TermsDocumentScreen()));
      },
      onEnterVerificationCode: () =>
          openManualAccountAction(context, AccountActionKind.verifyEmail),
      onSignIn: () {
        if (!mounted ||
            ModalRoute.of(context)?.isCurrent == false ||
            _state == AccountRequestState.submitting) {
          return;
        }
        Navigator.of(context).pop(true);
      },
    );
  }
}
