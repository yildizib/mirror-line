import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/ui/source_screens.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/ui/settings_action_feedback.dart';
import 'package:mirrorline/features/settings/ui/secure_storage_recovery.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class SourceStatusRoute extends ConsumerStatefulWidget {
  const SourceStatusRoute({
    this.onPairing,
    this.onRelayTest,
    this.onPermissions,
    this.onSignOut,
    this.onSettings,
    super.key,
  });

  final VoidCallback? onPairing;
  final VoidCallback? onRelayTest;
  final VoidCallback? onPermissions;
  final VoidCallback? onSignOut;
  final VoidCallback? onSettings;

  @override
  ConsumerState<SourceStatusRoute> createState() => _SourceStatusRouteState();
}

class _SourceStatusRouteState extends ConsumerState<SourceStatusRoute>
    with WidgetsBindingObserver {
  bool _attention = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(sourcePermissionStatusProvider);
      ref.invalidate(sourceMainNameProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final permissionResult = ref.watch(sourcePermissionStatusProvider);
    final permissions = permissionResult.valueOrNull;
    final mainName = ref.watch(sourceMainNameProvider).valueOrNull;
    ApprovedStatus status(SourcePermission permission) =>
        switch (permissions?[permission]) {
          PermissionState.denied ||
          PermissionState.permanentlyDenied => ApprovedStatus.disabled,
          // Permission alone does not establish that forwarding is active.
          PermissionState.granted ||
          PermissionState.unavailable ||
          PermissionState.unknown ||
          null => ApprovedStatus.unavailable,
        };
    final features = {
      SourceCapability.calls: status(SourcePermission.calls),
      SourceCapability.sms: status(SourcePermission.sms),
      SourceCapability.apps: status(SourcePermission.apps),
      SourceCapability.service: status(SourcePermission.service),
      SourceCapability.contacts: status(SourcePermission.contacts),
    };
    if (_attention) {
      return SourceAttentionScreen(
        features: features,
        notificationAccessGranted:
            permissions?[SourcePermission.apps] == PermissionState.granted,
        onResolve: (capability) async {
          final result = capability == SourceCapability.apps
              ? await ref.read(sourceNotificationAccessActionProvider)()
              : await ref
                    .read(settingsControllerProvider)
                    .openAppInfoSettings();
          if (context.mounted) showSettingsActionFeedback(context, result);
        },
        onBack: () => setState(() => _attention = false),
      );
    }
    return SourceStatusScreen(
      recovery: const SecureStorageRecovery(),
      state: SourceProtection.needsAttention,
      features: features,
      notificationAccessGranted:
          permissions?[SourcePermission.apps] == PermissionState.granted,
      mainName: mainName,
      onPairing: widget.onPairing,
      onRelayTest: widget.onRelayTest,
      onPermissions: widget.onPermissions,
      onSignOut: widget.onSignOut,
      onSettings: widget.onSettings,
      onRetry: permissionResult.hasError
          ? () => ref.invalidate(sourcePermissionStatusProvider)
          : null,
      onAttention: () => setState(() => _attention = true),
      onMain: mainName == null
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SourceMainInformationRoute(),
              ),
            ),
    );
  }
}

/// Read-only account information; an ACTIVE account device does not prove a
/// live connection.
class SourceMainInformationRoute extends ConsumerWidget {
  const SourceMainInformationRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(sourceMainNameProvider);
    return ApprovedPage(
      title: approvedText(context, 'Ana Telefon bilgisi', 'Main information'),
      onBack: () => Navigator.of(context).pop(),
      children: [
        if (result.isLoading)
          CircularProgressIndicator(
            semanticsLabel: approvedText(
              context,
              'Ana Telefon bilgisi yükleniyor',
              'Loading Main information',
            ),
          )
        else if (result.hasError) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              approvedText(
                context,
                'Ana Telefon bilgisi alınamıyor.',
                'Main information is unavailable.',
              ),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(sourceMainNameProvider),
            child: Text(approvedText(context, 'Yeniden dene', 'Try again')),
          ),
        ] else if (result.valueOrNull == null)
          Text(
            approvedText(
              context,
              'Tek bir etkin Ana Telefon belirlenemedi.',
              'We couldn’t identify one active Main Phone.',
            ),
          )
        else ...[
          Text(result.valueOrNull!),
          Text(
            approvedText(
              context,
              'Bağlantı durumu bilinmiyor.',
              'Connection status unknown.',
            ),
          ),
        ],
      ],
    );
  }
}
