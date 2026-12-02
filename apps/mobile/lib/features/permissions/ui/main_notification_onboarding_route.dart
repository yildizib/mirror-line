import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/permissions/ui_service/main_notification_onboarding_controller.dart';
import 'package:mirrorline/features/permissions/ui_service/permission_status_controller.dart';

/// The fresh Main setup asks only for notification permission.
class MainNotificationOnboardingRoute extends ConsumerStatefulWidget {
  const MainNotificationOnboardingRoute({required this.onContinue, super.key});
  final VoidCallback onContinue;

  @override
  ConsumerState<MainNotificationOnboardingRoute> createState() =>
      _MainNotificationOnboardingRouteState();
}

class _MainNotificationOnboardingRouteState
    extends ConsumerState<MainNotificationOnboardingRoute>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleMicrotask(() {
      if (mounted) {
        unawaited(
          ref.read(mainNotificationOnboardingControllerProvider).load(),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(mainNotificationOnboardingControllerProvider).refreshOnResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(mainNotificationOnboardingControllerProvider);
    final state = controller.busy || controller.permission == null
        ? PermissionPresentation.checking
        : switch (controller.permission) {
            PermissionState.granted => PermissionPresentation.granted,
            PermissionState.permanentlyDenied =>
              PermissionPresentation.permanentlyDenied,
            PermissionState.denied =>
              controller.hasResult
                  ? PermissionPresentation.denied
                  : PermissionPresentation.notRequested,
            PermissionState.unknown ||
            PermissionState.unavailable ||
            null => PermissionPresentation.unavailable,
          };
    return PopScope(
      canPop: false,
      child: MainNotificationPermissionScreen(
        state: state,
        busy: controller.busy || controller.permission == null,
        settingsFailed: controller.settingsFailed,
        onAllow: () => unawaited(controller.request()),
        onSettings: () => unawaited(controller.openSettings()),
        onContinue: widget.onContinue,
      ),
    );
  }
}
