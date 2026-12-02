import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/ui/source_screens.dart';
import 'package:mirrorline/features/home/ui_service/source_status_provider.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/settings/ui/secure_storage_recovery.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class SourceStatusRoute extends ConsumerStatefulWidget {
  const SourceStatusRoute({
    this.onPairing,
    this.onRelayTest,
    this.onPermissions,
    this.onSignOut,
    this.onSettings,
    this.onRemoveConnection,
    super.key,
  });

  final VoidCallback? onPairing;
  final VoidCallback? onRelayTest;
  final VoidCallback? onPermissions;
  final VoidCallback? onSignOut;
  final VoidCallback? onSettings;
  final VoidCallback? onRemoveConnection;

  @override
  ConsumerState<SourceStatusRoute> createState() => _SourceStatusRouteState();
}

class _SourceStatusRouteState extends ConsumerState<SourceStatusRoute>
    with WidgetsBindingObserver {
  bool _attention = false;
  bool _actionBusy = false;
  int _actionGeneration = 0;
  SourceCapability? _failedAction;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _actionGeneration++;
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
    final facts = ref.watch(sourceStatusFactsProvider);
    final mainResult = ref.watch(sourceMainNameProvider);
    final mainName = mainResult.isLoading || mainResult.hasError
        ? null
        : mainResult.valueOrNull;
    final permissionFacts = {
      SourceCapability.calls: facts.permission(SourcePermission.calls),
      SourceCapability.sms: facts.permission(SourcePermission.sms),
      SourceCapability.apps: facts.permission(SourcePermission.apps),
      SourceCapability.service: facts.permission(SourcePermission.service),
      SourceCapability.contacts: facts.permission(SourcePermission.contacts),
    };
    final features = {
      for (final entry in permissionFacts.entries)
        entry.key: switch (entry.value) {
          SourcePermissionFact.denied ||
          SourcePermissionFact.permanentlyDenied => ApprovedStatus.disabled,
          _ => ApprovedStatus.unavailable,
        },
    };
    if (_attention) {
      return SourceAttentionScreen(
        features: features,
        permissionFacts: permissionFacts,
        notificationAccessGranted:
            permissionFacts[SourceCapability.apps] ==
            SourcePermissionFact.granted,
        failedAction: _failedAction,
        busy: _actionBusy,
        onResolve: (capability) async {
          if (_actionBusy) return;
          final generation = ++_actionGeneration;
          setState(() {
            _actionBusy = true;
            _failedAction = null;
          });
          SettingsActionResult result;
          try {
            result = capability == SourceCapability.apps
                ? await ref.read(sourceNotificationAccessActionProvider)()
                : await ref
                      .read(settingsControllerProvider)
                      .openAppInfoSettings();
          } catch (_) {
            result = SettingsActionResult.failed;
          }
          if (!mounted || !_attention || generation != _actionGeneration) {
            return;
          }
          setState(() {
            _actionBusy = false;
            if (result == SettingsActionResult.failed ||
                result == SettingsActionResult.unavailable ||
                result == SettingsActionResult.denied) {
              _failedAction = capability;
            }
          });
        },
        onBack: () => setState(() {
          _actionGeneration++;
          _attention = false;
          _actionBusy = false;
          _failedAction = null;
        }),
      );
    }
    return SourceStatusScreen(
      recovery: const SecureStorageRecovery(),
      state: SourceProtection.needsAttention,
      neutralStatus: !facts.hasActionableDenial,
      features: features,
      permissionFacts: permissionFacts,
      notificationAccessGranted:
          permissionFacts[SourceCapability.apps] ==
          SourcePermissionFact.granted,
      mainStatus: mainResult.isLoading
          ? approvedText(
              context,
              'Ana Telefon bilgisi kontrol ediliyor…',
              'Checking Main information…',
            )
          : mainName == null
          ? approvedText(
              context,
              'Ana Telefon bilgisi ve bağlantı durumu bilinmiyor.',
              'Main information and connection status are unknown.',
            )
          : approvedText(
              context,
              'Ana Telefon kayıtlı; bağlantı durumu bilinmiyor.',
              'Main registered; connection status unknown.',
            ),
      onRetryMain:
          !mainResult.isLoading && (mainResult.hasError || mainName == null)
          ? () => ref.invalidate(sourceMainNameProvider)
          : null,
      mainName: mainName,
      onPairing: widget.onPairing,
      onRelayTest: widget.onRelayTest,
      onPermissions: widget.onPermissions,
      onSignOut: widget.onSignOut,
      onSettings: widget.onSettings,
      onRetry:
          permissionFacts.values.any(
            (fact) =>
                fact == SourcePermissionFact.unknown ||
                fact == SourcePermissionFact.readFailure,
          )
          ? () => ref.invalidate(sourcePermissionStatusProvider)
          : null,
      onAttention: () => setState(() => _attention = true),
      onMain: mainName == null
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SourceMainInformationRoute(
                  onRemoveConnection: widget.onRemoveConnection,
                ),
              ),
            ),
    );
  }
}

/// Read-only account information; an ACTIVE account device does not prove a
/// live connection.
class SourceMainInformationRoute extends ConsumerWidget {
  const SourceMainInformationRoute({this.onRemoveConnection, super.key});

  final VoidCallback? onRemoveConnection;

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
        if (onRemoveConnection != null &&
            !result.isLoading &&
            !result.hasError &&
            result.valueOrNull != null)
          TextButton(
            onPressed: onRemoveConnection,
            child: Text(
              approvedText(context, 'Bağlantıyı kaldır', 'Remove connection'),
            ),
          ),
      ],
    );
  }
}
