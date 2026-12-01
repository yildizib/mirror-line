import 'package:flutter/material.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

void showSettingsActionFeedback(
  BuildContext context,
  SettingsActionResult result,
) {
  final l = AppLocalizations.of(context);
  final message = switch (result) {
    SettingsActionResult.granted => l.settingsActionGranted,
    SettingsActionResult.denied => l.settingsActionDenied,
    SettingsActionResult.opened => l.settingsActionOpened,
    SettingsActionResult.unavailable => l.settingsActionUnavailable,
    SettingsActionResult.failed => l.settingsActionFailed,
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
