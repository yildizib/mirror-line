import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Fresh Source setup. Permission results never imply forwarding is active.
class SourcePermissionOnboardingRoute extends ConsumerStatefulWidget {
  const SourcePermissionOnboardingRoute({required this.onCompleted, super.key});
  final VoidCallback onCompleted;

  @override
  ConsumerState<SourcePermissionOnboardingRoute> createState() =>
      _SourcePermissionOnboardingRouteState();
}

class _SourcePermissionOnboardingRouteState
    extends ConsumerState<SourcePermissionOnboardingRoute>
    with WidgetsBindingObserver {
  static const _steps = [
    SourceCapability.calls,
    SourceCapability.sms,
    SourceCapability.apps,
  ];
  int _step = -1;
  bool _busy = false;
  bool _actionFailed = false;
  bool _resumePending = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_busy) {
      _resumePending = true;
    } else {
      ref.invalidate(permissionStatusProvider(false));
    }
  }

  PermissionPresentation _state(PermissionState? state, bool loading) {
    if (loading) return PermissionPresentation.checking;
    return switch (state) {
      PermissionState.granted => PermissionPresentation.granted,
      PermissionState.denied => PermissionPresentation.denied,
      PermissionState.permanentlyDenied =>
        PermissionPresentation.permanentlyDenied,
      PermissionState.unavailable => PermissionPresentation.unavailable,
      PermissionState.unknown || null => PermissionPresentation.unknown,
    };
  }

  Future<void> _act(
    SourceCapability capability, {
    required bool settings,
    bool checkOnly = false,
  }) async {
    if (_busy) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _actionFailed = false;
    });
    try {
      final actions = ref.read(permissionActionsProvider);
      if (!checkOnly && settings) {
        final opened = capability == SourceCapability.apps
            ? await actions.openNotificationAccessSettings()
            : await actions.openSettings();
        if (!opened && mounted && generation == _generation) {
          setState(() => _actionFailed = true);
        }
      } else if (!checkOnly && capability == SourceCapability.calls) {
        final completed = await actions.requestCalls();
        if (!completed && mounted && generation == _generation) {
          setState(() => _actionFailed = true);
        }
      } else if (!checkOnly && capability == SourceCapability.sms) {
        final completed = await actions.requestSms();
        if (!completed && mounted && generation == _generation) {
          setState(() => _actionFailed = true);
        }
      }
      if (mounted && generation == _generation) {
        final _ = await ref.refresh(permissionStatusProvider(false).future);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _actionFailed = true);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
        if (_resumePending) {
          _resumePending = false;
          ref.invalidate(permissionStatusProvider(false));
        }
      }
    }
  }

  void _next() {
    if (_busy) return;
    if (_step == _steps.length - 1) {
      widget.onCompleted();
    } else {
      setState(() {
        _step++;
        _actionFailed = false;
      });
    }
  }

  void _back() {
    if (_busy || _step < 0) return;
    setState(() {
      _step--;
      _actionFailed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(permissionStatusProvider(false));
    final loading = result.isLoading;
    final values = result.valueOrNull;
    final states = {
      SourceCapability.calls: _state(values?[PermissionKind.calls], loading),
      SourceCapability.sms: _state(values?[PermissionKind.sms], loading),
      SourceCapability.apps: _state(values?[PermissionKind.appAccess], loading),
    };
    final screen = _step < 0
        ? SourcePermissionOverviewScreen(
            states: states,
            availableCapabilities: _steps.toSet(),
            permissionOnly: true,
            busy: _busy,
            onCapability: (capability) {
              if (_busy) return;
              setState(() {
                _step = _steps.indexOf(capability);
                _actionFailed = false;
              });
            },
            onContinue: _next,
          )
        : SourceCapabilityPermissionScreen(
            capability: _steps[_step],
            state: states[_steps[_step]]!,
            permissionOnly: true,
            busy: _busy,
            actionFailed: _actionFailed,
            guidance: approvedText(
              context,
              'İzin verilmesi, aktarımın etkin olduğunu göstermez.',
              'A granted permission does not mean forwarding is active.',
            ),
            onRequest: () => _act(_steps[_step], settings: false),
            onCheck: () =>
                _act(_steps[_step], settings: false, checkOnly: true),
            onSettings: () => _act(_steps[_step], settings: true),
            onContinue: _next,
          );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: screen,
    );
  }
}
