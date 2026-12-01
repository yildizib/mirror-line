import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class SecureStorageRecovery extends ConsumerWidget {
  const SecureStorageRecovery({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncRecoveryStateProvider);
    if (state == SyncRecoveryState.normal) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final message = switch (state) {
      SyncRecoveryState.normal => '',
      SyncRecoveryState.secureStorageAccessCancelled =>
        l.settingsSecureStorageCancelled,
      SyncRecoveryState.retrying => l.settingsSecureStorageRetrying,
      SyncRecoveryState.recoveryFailed => l.settingsSecureStorageFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        TextButton(
          onPressed: state == SyncRecoveryState.retrying
              ? null
              : () => ref
                    .read(settingsControllerProvider)
                    .retrySecureStorageAccess(),
          child: Text(l.settingsSecureStorageRetry),
        ),
      ],
    );
  }
}
