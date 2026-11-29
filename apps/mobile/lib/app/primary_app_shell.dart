import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/device_enrollment_controller.dart';
import 'package:mirrorline/app/authenticated_app_shell.dart';
import 'package:mirrorline/features/home/ui/source_screens.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Primary launch composition: account UI talks only to its UI-service.
class PrimaryAppShell extends ConsumerStatefulWidget {
  const PrimaryAppShell({super.key});
  @override
  ConsumerState<PrimaryAppShell> createState() => _PrimaryAppShellState();
}

class _PrimaryAppShellState extends ConsumerState<PrimaryAppShell> {
  var _request = AccountRequestState.idle;
  _AccountRoute _route = _AccountRoute.signIn;
  DeviceEnrollmentChallenge? _challenge;
  PhoneRole? _role;

  Future<void> _login(String email, String password) async {
    setState(() {
      _request = AccountRequestState.submitting;
    });
    try {
      final result = await ref
          .read(accountControllerProvider)
          .login(AccountCredentials(email: email, password: password));
      if (!mounted) return;
      switch (result) {
        case AccountSuccess<LoginOutcome>(value: AuthenticatedLogin()):
          _showAuthenticatedHome();
        case AccountSuccess<LoginOutcome>(
          value: EnrollmentRequiredLogin(challenge: final challenge),
        ):
          setState(() {
            _challenge = challenge;
            _role = null;
            _request = AccountRequestState.idle;
            _route = _AccountRoute.chooseRole;
          });
        case AccountFailureResult<LoginOutcome>():
          setState(() => _request = AccountRequestState.failed);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _request = AccountRequestState.offline;
        });
      }
    }
  }

  void _showAuthenticatedHome() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AuthenticatedAppShell()),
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
          _showAuthenticatedHome();
        } else {
          setState(() => _route = _AccountRoute.sourcePairing);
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
    SourceRoleActivationResult result;
    try {
      result = await ref
          .read(sourceRoleActivationControllerProvider)
          .activate();
    } catch (_) {
      result = SourceRoleActivationResult.unavailable;
    }
    if (!mounted) return;
    setState(() {
      _route = result == SourceRoleActivationResult.activated
          ? _AccountRoute.sourceStatus
          : _AccountRoute.sourceActivationFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final role = _role;
    return switch (_route) {
      _AccountRoute.signIn => SignInScreen(
        viewModel: SignInViewModel(state: _request),
        onSubmit: _login,
        onForgotPassword: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const _ForgotPasswordRoute()),
        ),
        onCreateAccount: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const _CreateAccountRoute()),
        ),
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
      _AccountRoute.sourcePairing => _SourceEnrollmentPairingRoute(
        onExit: () => setState(() => _route = _AccountRoute.signIn),
        onCompleted: _activateSource,
      ),
      _AccountRoute.sourceActivating => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      _AccountRoute.sourceActivationFailed => ApprovedPage(
        title: 'Source activation unavailable',
        children: [
          const Text(
            'Pairing completed, but this phone could not start Source mode.',
          ),
          ApprovedAction(label: 'Try again', onPressed: _activateSource),
          TextButton(
            onPressed: () =>
                setState(() => _route = _AccountRoute.sourcePairing),
            child: const Text('Back to pairing'),
          ),
        ],
      ),
      _AccountRoute.sourceStatus => SourceStatusScreen(
        // Pairing completion establishes membership, not permission grants
        // or the current forwarding connection.
        state: SourceProtection.needsAttention,
        features: const {},
        onAttention: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => SourceAttentionScreen(
              features: {
                for (final capability in SourceCapability.values.take(5))
                  capability: ApprovedStatus.unavailable,
              },
              onResolve: (_) {},
              onBack: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        onMain: null,
        onResume: () {},
      ),
      _ => SignInScreen(
        viewModel: const SignInViewModel(),
        onSubmit: _login,
        onForgotPassword: () {},
        onCreateAccount: () {},
      ),
    };
  }
}

enum _AccountRoute {
  signIn,
  chooseRole,
  confirmRole,
  registerDevice,
  sourcePairing,
  sourceActivating,
  sourceActivationFailed,
  sourceStatus,
}

class _SourceEnrollmentPairingRoute extends ConsumerWidget {
  const _SourceEnrollmentPairingRoute({
    required this.onExit,
    required this.onCompleted,
  });

  final VoidCallback onExit;
  final Future<void> Function() onCompleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presenter = ref.watch(sourceEnrollmentPairingPresenterProvider);
    return presenter.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => Scaffold(
        body: Center(
          child: TextButton(onPressed: onExit, child: const Text('Back')),
        ),
      ),
      data: (value) => value == null
          ? Scaffold(
              body: Center(
                child: TextButton(onPressed: onExit, child: const Text('Back')),
              ),
            )
          : ApprovedPairingFlow(
              presenter: value,
              onExit: onExit,
              onCompleted: () {
                // The parent owns typed activation state and handles all
                // failures after this server-verified completion.
                unawaited(onCompleted());
              },
              onManageDevices: onExit,
            ),
    );
  }
}

class _ForgotPasswordRoute extends ConsumerStatefulWidget {
  const _ForgotPasswordRoute();

  @override
  ConsumerState<_ForgotPasswordRoute> createState() =>
      _ForgotPasswordRouteState();
}

class _ForgotPasswordRouteState extends ConsumerState<_ForgotPasswordRoute> {
  var _state = AccountRequestState.idle;

  Future<void> _submit(String email) async {
    setState(() => _state = AccountRequestState.submitting);
    try {
      final result = await ref
          .read(accountControllerProvider)
          .requestPasswordReset(email);
      if (mounted) {
        setState(
          () => _state = result is AccountSuccess<void>
              ? AccountRequestState.success
              : AccountRequestState.failed,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _state = AccountRequestState.offline);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ForgotPasswordScreen(state: _state, onSubmit: _submit);
}

class _CreateAccountRoute extends ConsumerStatefulWidget {
  const _CreateAccountRoute();

  @override
  ConsumerState<_CreateAccountRoute> createState() =>
      _CreateAccountRouteState();
}

class _CreateAccountRouteState extends ConsumerState<_CreateAccountRoute> {
  var _state = AccountRequestState.idle;

  Future<void> _submit(
    String email,
    String password,
    String confirmation,
    bool termsAccepted,
  ) async {
    if (password != confirmation || !termsAccepted) return;
    setState(() => _state = AccountRequestState.submitting);
    try {
      final result = await ref
          .read(accountControllerProvider)
          .register(AccountCredentials(email: email, password: password));
      if (mounted) {
        setState(
          () => _state = result is AccountSuccess<AccountRegistration>
              ? AccountRequestState.success
              : AccountRequestState.failed,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _state = AccountRequestState.offline);
    }
  }

  @override
  Widget build(BuildContext context) => CreateAccountScreen(
    viewModel: CreateAccountViewModel(state: _state),
    onSubmit: _submit,
    onSignIn: () => Navigator.of(context).pop(),
  );
}
