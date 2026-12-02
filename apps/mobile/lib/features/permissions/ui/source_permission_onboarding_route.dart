import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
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
    SourceCapability.service,
    SourceCapability.contacts,
    SourceCapability.battery,
    SourceCapability.autoStart,
  ];
  int _step = -1;
  bool _busy = false;
  bool _actionFailed = false;
  bool _resumePending = false;
  bool _contactsSkipped = false;
  bool _returnToSummary = false;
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
      ref.invalidate(reliabilityStatusProvider);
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
      var completed = true;
      if (!checkOnly && capability == SourceCapability.battery) {
        final current = ref
            .read(reliabilityStatusProvider)
            .valueOrNull
            ?.battery;
        final controller = ref.read(settingsControllerProvider);
        final result = current == PermissionState.denied
            ? await controller.requestIgnoreBatteryOptimizations()
            : await controller.openAppInfoSettings();
        completed =
            result != PlatformActionResult.failed &&
            result != PlatformActionResult.unavailable;
      } else if (!checkOnly && capability == SourceCapability.autoStart) {
        final result = await ref
            .read(settingsControllerProvider)
            .openAutoStartSettings();
        completed = result == PlatformActionResult.opened;
      } else if (!checkOnly && settings) {
        completed = capability == SourceCapability.apps
            ? await actions.openNotificationAccessSettings()
            : await actions.openSettings();
      } else if (!checkOnly && capability == SourceCapability.calls) {
        completed = await actions.requestCalls();
      } else if (!checkOnly && capability == SourceCapability.sms) {
        completed = await actions.requestSms();
      } else if (!checkOnly && capability == SourceCapability.service) {
        completed = await actions.requestSourceNotifications();
      } else if (!checkOnly && capability == SourceCapability.contacts) {
        setState(() => _contactsSkipped = false);
        completed = await actions.requestContacts();
      }
      if (!completed && mounted && generation == _generation) {
        setState(() => _actionFailed = true);
      }
      if (mounted && generation == _generation) {
        final _ = await ref.refresh(permissionStatusProvider(false).future);
        if (mounted && generation == _generation) {
          ref.invalidate(reliabilityStatusProvider);
        }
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
          ref.invalidate(reliabilityStatusProvider);
        }
      }
    }
  }

  void _next() {
    if (_busy) return;
    if (_step == _steps.length) {
      widget.onCompleted();
    } else {
      setState(() {
        if (_returnToSummary) {
          _step = _steps.length;
          _returnToSummary = false;
        } else {
          _step++;
        }
        _actionFailed = false;
      });
    }
  }

  void _back() {
    if (_busy || _step < 0) return;
    setState(() {
      if (_returnToSummary) {
        _step = _steps.length;
        _returnToSummary = false;
      } else {
        _step--;
      }
      _actionFailed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(permissionStatusProvider(false));
    final loading = result.isLoading;
    final values = result.valueOrNull;
    final reliability = ref.watch(reliabilityStatusProvider);
    final reliabilityValue = reliability.valueOrNull;
    final reliabilityLoading = reliability.isLoading;
    final states = {
      SourceCapability.calls: _state(values?[PermissionKind.calls], loading),
      SourceCapability.sms: _state(values?[PermissionKind.sms], loading),
      SourceCapability.apps: _state(values?[PermissionKind.appAccess], loading),
      SourceCapability.service: _state(
        values?[PermissionKind.notifications],
        loading,
      ),
      SourceCapability.contacts:
          _contactsSkipped &&
              values?[PermissionKind.contacts] != PermissionState.granted &&
              !loading
          ? PermissionPresentation.skipped
          : _state(values?[PermissionKind.contacts], loading),
      SourceCapability.battery: _state(
        reliabilityValue?.battery,
        reliabilityLoading,
      ),
      SourceCapability.autoStart: reliabilityLoading
          ? PermissionPresentation.checking
          : reliabilityValue == null
          ? PermissionPresentation.unknown
          : !reliabilityValue.androidSupported ||
                !reliabilityValue.autoStartAvailable
          ? PermissionPresentation.unavailable
          : PermissionPresentation.recommended,
    };
    final tr = Localizations.localeOf(context).languageCode == 'tr';
    final batteryLabel = reliabilityLoading
        ? null
        : switch (reliabilityValue?.battery) {
            PermissionState.granted =>
              tr
                  ? 'Pil optimizasyonu devre dışı'
                  : 'Battery optimization is off',
            PermissionState.denied || PermissionState.permanentlyDenied =>
              tr ? 'Pil optimizasyonu etkin' : 'Battery optimization is on',
            _ => null,
          };
    final autoStartLabel = reliabilityLoading
        ? null
        : reliabilityValue?.androidSupported == true
        ? (tr
              ? 'Otomatik başlatma durumu doğrulanamaz'
              : 'Auto-start status cannot be verified')
        : null;
    final labels = <SourceCapability, String>{};
    if (batteryLabel != null) labels[SourceCapability.battery] = batteryLabel;
    if (autoStartLabel != null) {
      labels[SourceCapability.autoStart] = autoStartLabel;
    }
    final summary = _step == _steps.length;
    final screen = _step < 0 || summary
        ? SourcePermissionOverviewScreen(
            states: states,
            statusLabels: labels,
            summary: summary,
            permissionOnly: true,
            busy: _busy,
            onCapability: (capability) {
              if (_busy) return;
              setState(() {
                _returnToSummary = summary;
                _step = _steps.indexOf(capability);
                _actionFailed = false;
              });
            },
            onContinue: _next,
          )
        : SourceCapabilityPermissionScreen(
            capability: _steps[_step],
            state: states[_steps[_step]]!,
            statusLabel: labels[_steps[_step]],
            unavailableMessage:
                _steps[_step] == SourceCapability.autoStart &&
                    reliabilityValue?.androidSupported == true
                ? approvedText(
                    context,
                    'Bu cihaz için ayar ekranı bilinmiyor.',
                    'No known settings screen for this device.',
                  )
                : null,
            permissionOnly: true,
            busy: _busy,
            actionFailed: _actionFailed,
            guidance: _steps[_step] == SourceCapability.autoStart
                ? approvedText(
                    context,
                    'Üretici ayarları varsa kontrol et; durum doğrulanamaz.',
                    'If available, check manufacturer settings; the status cannot be verified.',
                  )
                : approvedText(
                    context,
                    'İzin verilmesi, aktarımın etkin olduğunu göstermez.',
                    'A granted permission does not mean forwarding is active.',
                  ),
            onRequest: () => _act(_steps[_step], settings: false),
            onCheck: () =>
                _act(_steps[_step], settings: false, checkOnly: true),
            onSettings: () => _act(_steps[_step], settings: true),
            onSkip: _steps[_step] == SourceCapability.contacts
                ? () {
                    setState(() => _contactsSkipped = true);
                    _next();
                  }
                : null,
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
