// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'MirrorLine';

  @override
  String get splashTagline => 'Two phones, end-to-end encrypted connection';

  @override
  String get navHome => 'Home';

  @override
  String get navCalls => 'Calls';

  @override
  String get navSms => 'SMS';

  @override
  String get navNotifications => 'Notifications';

  @override
  String get navSettings => 'Settings';

  @override
  String get homeFeedLoadError => 'Could not load activity.';

  @override
  String get homeFeedUpdateError =>
      'Could not update activity. Showing loaded events.';

  @override
  String get homeFeedEmpty => 'No activity yet';

  @override
  String get roleTitle => 'Role Selection';

  @override
  String get rolePrompt => 'Which role should this phone take?';

  @override
  String get roleHint => 'You can change the role later in settings.';

  @override
  String get roleMain => 'Main Phone';

  @override
  String get roleMainDesc =>
      'Sees notifications, can reject calls, reply to SMS.';

  @override
  String get roleSource => 'Other Phone';

  @override
  String get roleSourceDesc =>
      'The device with the SIM that captures call and SMS events in the background.';

  @override
  String get roleMainSelected => 'Main Phone selected';

  @override
  String get roleSourceSelected => 'Other Phone selected';

  @override
  String get batteryDialogTitle => 'Reliable background operation';

  @override
  String get batteryDialogBody =>
      'Since this device is the \"Other Phone\", it must keep running continuously, even with the screen off, to capture call/SMS events. You need to exempt this app from Android\'s battery optimization.\n\nNote: this means slightly higher battery consumption -- a conscious trade-off for keeping the connection alive. You can also enable this later in Settings.';

  @override
  String get later => 'Later';

  @override
  String get setupNow => 'Set Up Now';

  @override
  String get pairingTitle => 'Pair Device';

  @override
  String get pairingShowQr => 'Show QR';

  @override
  String get pairingScanQr => 'Scan QR';

  @override
  String get pairingSelectRoleFirst => 'You must select a role first.';

  @override
  String get pairingSelectRoleButton => 'Select Role';

  @override
  String get pairingOtherScanHint => 'Have the other phone scan this QR code.';

  @override
  String get pairingRequestReceived => 'Pairing request received!';

  @override
  String get verificationCodeLabel => 'VERIFICATION CODE';

  @override
  String get pairingCodeMatch => 'The code must be the same on both devices.';

  @override
  String pairingWaiting(String device) {
    return 'Waiting to pair with $device...';
  }

  @override
  String get pairingCancel => 'Cancel';

  @override
  String get pairingRetry => 'Retry';

  @override
  String get pairingScanPrompt => 'Scan the other device\'s QR code';

  @override
  String get pairingStartScan => 'Start Scanning';

  @override
  String get pairingRequestTitle => 'Pairing Request';

  @override
  String pairingRequestFrom(String device) {
    return '$device wants to pair with you.';
  }

  @override
  String get pairingReject => 'Reject';

  @override
  String get pairingConfirm => 'Confirm';

  @override
  String get pairingConfirmTitle => 'Confirm Pairing';

  @override
  String pairingConfirmBody(String device) {
    return 'You will pair with $device.';
  }

  @override
  String pairingPairedWith(String device) {
    return 'Paired with $device!';
  }

  @override
  String get pairingInvalidQr => 'Invalid QR code format';

  @override
  String get pairingUnknownDevice => 'Unknown Device';

  @override
  String get pairingErrorConnectionFailed => 'Could not connect.';

  @override
  String get pairingErrorRejectedOrTimedOut =>
      'Pairing was rejected or timed out.';

  @override
  String get pairingErrorHandshake => 'Pairing error';

  @override
  String get pairingErrorRejected => 'Pairing rejected.';

  @override
  String get pairingErrorAckTimeout =>
      'Pairing could not complete (no confirmation from the other device). Try again.';

  @override
  String get settingsThisDevice => 'This Device';

  @override
  String get settingsNoDeviceInfo => 'No device info yet. Select a role.';

  @override
  String get settingsPairedDevice => 'Paired Device';

  @override
  String get settingsNotPairedHint =>
      'Not paired yet. Scan on the other device:';

  @override
  String get settingsConnectionDiag => 'Connection Diagnostics';

  @override
  String get settingsLocalIp => 'This device IP';

  @override
  String get settingsPeerIp => 'Peer device IP';

  @override
  String get settingsServer => 'Server';

  @override
  String settingsServerRunning(int port) {
    return 'running (port $port)';
  }

  @override
  String get settingsServerStopped => 'stopped';

  @override
  String get settingsLastBeacon => 'Last beacon';

  @override
  String get settingsNoBeacon => 'none yet';

  @override
  String get settingsConnectAttempts => 'Attempt count';

  @override
  String get settingsPairedDevices => 'Paired Devices';

  @override
  String get settingsNoPairedDevices => 'No paired devices yet.';

  @override
  String get settingsPort => 'Port';

  @override
  String get settingsIpLabel => 'IP';

  @override
  String get settingsPublicKeyLabel => 'Public Key';

  @override
  String get settingsRoleLabel => 'Role';

  @override
  String get settingsCounterpartSuffix => ' (peer)';

  @override
  String get settingsIpUnknown => 'unknown';

  @override
  String get settingsForceReconnect => 'Force Reconnect';

  @override
  String get settingsForceConnectTitle => 'Connecting...';

  @override
  String get settingsForceConnectNoPeer => 'No paired device';

  @override
  String get settingsForceConnectDone => 'Connected';

  @override
  String get settingsForceConnectFailed => 'Could not connect';

  @override
  String get settingsForceConnectClose => 'Close';

  @override
  String get settingsPairDevice => 'Pair Device';

  @override
  String get settingsChangeRole => 'Change Role';

  @override
  String get settingsSystem => 'System';

  @override
  String get settingsRemoveBatteryOpt => 'Remove battery optimization';

  @override
  String get settingsRemoveBatteryOptDesc =>
      'For the app to run reliably in the background';

  @override
  String get settingsBatteryOpened => 'Battery settings opened';

  @override
  String get settingsActionGranted => 'Permission granted.';

  @override
  String get settingsActionDenied => 'Permission was not granted.';

  @override
  String get settingsActionOpened =>
      'Settings opened. Review the setting there.';

  @override
  String get settingsActionUnavailable => 'Not available on this device.';

  @override
  String get settingsActionFailed =>
      'Could not complete the action. Try again.';

  @override
  String get settingsWatchedAppsLoadFailed =>
      'Could not load installed apps. Try again.';

  @override
  String get settingsRetry => 'Retry';

  @override
  String get settingsSecureStorageCancelled =>
      'Secure storage access was cancelled. Retry to resume syncing.';

  @override
  String get settingsSecureStorageFailed =>
      'Secure storage access failed. Try again.';

  @override
  String get settingsSecureStorageRetry => 'Retry secure storage access';

  @override
  String get settingsSecureStorageRetrying =>
      'Retrying secure storage access...';

  @override
  String get settingsNotifAccess => 'Notification access';

  @override
  String get settingsNotifAccessDesc =>
      'Required to mirror notifications from the other phone';

  @override
  String get settingsWatchedApps => 'Watched apps';

  @override
  String get settingsWatchedAppsDesc =>
      'Choose which apps\' notifications get mirrored';

  @override
  String get watchedAppsTitle => 'Watched apps';

  @override
  String get watchedAppsSearchHint => 'Search apps...';

  @override
  String get settingsRunTests => 'Run tests';

  @override
  String get settingsRunTestsDesc =>
      'Send a fake call, SMS and notification to the paired device';

  @override
  String get runTestsTitle => 'Run tests';

  @override
  String get runTestsButton => 'Run tests';

  @override
  String get runTestsEmpty => 'No tests run yet';

  @override
  String get runTestsSent => 'Sent';

  @override
  String get runTestsQueued => 'Queued';

  @override
  String get runTestsCallType => 'Test call';

  @override
  String get runTestsSmsType => 'Test SMS';

  @override
  String get runTestsNotificationType => 'Test notification';

  @override
  String get runTestsNotConnected =>
      'You must be connected to a paired device to run tests';

  @override
  String get settingsKeepPermissions => 'Don\'t remove permissions when unused';

  @override
  String get settingsKeepPermissionsDesc =>
      'Turn off \"Remove permissions if unused\" (\"App not in use\" on HyperOS) in App Info -- if left on, Android may revoke SMS/call permissions after a few months';

  @override
  String get settingsAutoStart => 'Background autostart permission';

  @override
  String get settingsAutoStartKnown =>
      'This device\'s manufacturer (Xiaomi/Huawei/OPPO/Vivo/Samsung etc.) may apply extra background restrictions -- add this app to the allowlist here';

  @override
  String get settingsAutoStartFallback =>
      'If manufacturer settings aren\'t found, App Info opens';

  @override
  String get settingsBatterySaver => 'Battery saver exception';

  @override
  String get settingsBatterySaverDesc =>
      'This device\'s manufacturer (HyperOS/MIUI) uses a separate battery saver list -- select \"No restrictions\" here too so the connection doesn\'t drop with the screen off';

  @override
  String get settingsResetDevice => 'Reset Device';

  @override
  String get settingsResetDesc => 'Delete all data and generate new QR';

  @override
  String get settingsResetConfirmTitle => 'Reset Device';

  @override
  String get settingsResetConfirmBody =>
      'All pairing info, call and SMS history will be deleted. A new QR will be generated.';

  @override
  String get settingsResetDone => 'Device reset';

  @override
  String get settingsDangerZone => 'Danger Zone';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System language';

  @override
  String get connStatusConnected => 'Connected';

  @override
  String get connStatusDisconnected => 'Disconnected';

  @override
  String get connStatusConnecting => 'Connecting...';

  @override
  String get connBannerOffline =>
      'No connection. Searching for peer; make sure you\'re on the same WiFi network.';

  @override
  String get connErrorServerStartFailed => 'Could not start server';

  @override
  String get connErrorPeerIpUnknown =>
      'Peer device IP unknown (waiting for beacon)';

  @override
  String get connErrorConnectFailed =>
      'Connection failed (server down or unreachable)';

  @override
  String get callStatusRinging => 'Ringing';

  @override
  String get callStatusAnswered => 'Answered';

  @override
  String get callStatusMissed => 'Missed';

  @override
  String get callStatusRejected => 'Rejected';

  @override
  String get callStatusEnded => 'Ended';

  @override
  String get callStatusFailed => 'Failed';

  @override
  String get callUnknownNumber => 'Unknown number';

  @override
  String get callsEmpty => 'No incoming calls yet';

  @override
  String callsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get callsDeleteSelected => 'Delete selected calls';

  @override
  String callsDeleteConfirmBody(int groups, int count) {
    return '$count calls from $groups contacts will be permanently deleted.';
  }

  @override
  String get callsDeleted => 'Selected calls deleted';

  @override
  String callsCallCount(int count) {
    return '$count calls';
  }

  @override
  String get callsRejected => 'Call rejected';

  @override
  String get callsSelectMode => 'Select calls';

  @override
  String callsDeleteOne(int count) {
    return '$count call(s) will be permanently deleted.';
  }

  @override
  String get smsStatusReceived => 'Received';

  @override
  String get smsStatusSent => 'Sent';

  @override
  String get smsStatusDelivered => 'Delivered';

  @override
  String get smsStatusSending => 'Sending';

  @override
  String get smsStatusFailed => 'Failed';

  @override
  String get smsUnknownSender => 'Unknown sender';

  @override
  String get smsEmpty => 'No messages yet';

  @override
  String smsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get smsDeleteSelected => 'Delete selected conversations';

  @override
  String smsDeleteConfirmBody(int count) {
    return '$count conversation(s) and all their messages will be permanently deleted.';
  }

  @override
  String get smsDeleted => 'Selected conversations deleted';

  @override
  String get smsSelectMode => 'Select messages';

  @override
  String get smsReplyHint => 'Type your reply...';

  @override
  String get runTestsCallLabel => 'MirrorLine Test Call';

  @override
  String get runTestsSmsBody =>
      'This is a test SMS from MirrorLine diagnostics.';

  @override
  String get runTestsNotificationApp => 'MirrorLine Test';

  @override
  String get runTestsNotificationTitle => 'Test Notification';

  @override
  String get runTestsNotificationBody =>
      'This is a test notification from MirrorLine diagnostics.';

  @override
  String get notificationsEmpty => 'No notifications yet';

  @override
  String notificationsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get notificationsDeleteSelected => 'Delete selected notifications';

  @override
  String notificationsDeleteConfirmBody(int count) {
    return '$count notification(s) will be permanently deleted.';
  }

  @override
  String get notificationsDeleted => 'Selected notifications deleted';

  @override
  String notificationsEventCount(int count) {
    return '$count notifications';
  }

  @override
  String get notificationsSelectMode => 'Select notifications';

  @override
  String notificationsDeleteOne(int count) {
    return '$count notification(s) will be permanently deleted.';
  }

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonReset => 'Reset';

  @override
  String get commonCancel => 'Cancel';

  @override
  String commonError(String error) {
    return 'Error: $error';
  }

  @override
  String get commonSelect => 'Select';

  @override
  String get commonDeleteSelected => 'Delete selected';

  @override
  String get commonToday => 'Today';

  @override
  String get commonYesterday => 'Yesterday';

  @override
  String get welcomeTitle => 'Keep track of your phones in one place';

  @override
  String get welcomeBody =>
      'See calls, messages, and selected app notifications on your Main Phone.';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authConfirmPassword => 'Confirm password';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get authForgotPassword => 'Forgot password';

  @override
  String get authHaveAccount => 'Already have an account?';

  @override
  String get authNoAccount => 'Don’t have an account?';

  @override
  String get authTerms =>
      'I have read and accept the Terms and Privacy Notice.';

  @override
  String get termsDocumentTitle => 'Terms and Conditions';

  @override
  String termsDocumentVersion(int version) {
    return 'Version $version';
  }

  @override
  String get termsDocumentUnavailable =>
      'The terms are unavailable right now. Try again.';

  @override
  String get termsDocumentRetry => 'Retry';

  @override
  String get authRequired => 'This field is required.';

  @override
  String get authInvalidEmail => 'Enter a valid email address.';

  @override
  String get authPasswordMismatch => 'Passwords do not match.';

  @override
  String get authWrongCredentials => 'The email or password is incorrect.';

  @override
  String get authVerificationRequired =>
      'Verify your email before signing in. Enter your confirmation code.';

  @override
  String get authSignInUnavailable =>
      'Sign-in is unavailable right now. Try again.';

  @override
  String get authRegistrationFailed =>
      'The registration request could not be completed. Try again.';

  @override
  String get authRegistrationAccepted =>
      'Your registration request was accepted. Email verification is required; delivery is not confirmed.';

  @override
  String get authResetRequestFailed =>
      'The password reset request could not be completed. Try again.';

  @override
  String get authTermsRequired => 'You must accept the terms.';

  @override
  String get authEmailExists => 'An account already exists for this email.';

  @override
  String get authConnectionFailed =>
      'Couldn’t connect. Your entries were kept; you can try again.';

  @override
  String get authSigningIn => 'Signing in…';

  @override
  String get authCreating => 'Creating account…';

  @override
  String get accountActionCode => 'Confirmation code';

  @override
  String get accountActionVerifyBody =>
      'Confirm that you want to verify your email address.';

  @override
  String get accountActionResetBody =>
      'Enter a new password and confirm the change.';

  @override
  String get accountActionConfirmVerify => 'Confirm email verification';

  @override
  String get accountActionConfirmReset => 'Confirm password change';

  @override
  String get accountActionWorking => 'Please wait…';

  @override
  String get accountActionResetValidationFailed =>
      'The reset request could not be validated. The code may be invalid, expired or already used.';

  @override
  String get accountActionRequestNewLink => 'Request a new reset link';

  @override
  String get accountActionFailed =>
      'This code is invalid, expired or already used.';

  @override
  String get accountActionUnavailable =>
      'The request could not be completed. Try again.';

  @override
  String get accountActionPasswordInvalid =>
      'Choose a password that meets all requirements.';

  @override
  String get accountActionCongratulations => 'Congratulations!';

  @override
  String get accountActionVerified => 'Your email address has been verified.';

  @override
  String get accountActionOk => 'OK';

  @override
  String get passwordLength => 'At least 12 characters';

  @override
  String get passwordUppercase => 'An uppercase letter';

  @override
  String get passwordLowercase => 'A lowercase letter';

  @override
  String get passwordNumber => 'A number';

  @override
  String get verifyTitle => 'Verify your email';

  @override
  String verifyBody(String email) {
    return 'We sent a verification link to $email.';
  }

  @override
  String get verifyCheckAgain => 'Check again';

  @override
  String get verifyResend => 'Resend verification email';

  @override
  String get verifyChangeEmail => 'Change email';

  @override
  String verifyCooldown(int seconds) {
    return 'You can resend in $seconds seconds.';
  }

  @override
  String get verifyExpired =>
      'This verification link has expired. Request a new one.';

  @override
  String get verifySuccess => 'Email verified.';

  @override
  String get verifySent => 'Verification email sent again.';

  @override
  String get verifyResendFailed =>
      'Verification email couldn’t be resent. Try again.';

  @override
  String get verifyCheckFailed =>
      'Couldn’t check verification. Try again or sign in.';

  @override
  String get resetTitle => 'Reset your password';

  @override
  String get resetBody =>
      'Enter your email to request password reset instructions.';

  @override
  String get resetSend => 'Request reset instructions';

  @override
  String get resetSentTitle => 'Request accepted';

  @override
  String get resetSentBody =>
      'Your request was accepted. If an account matches, instructions may be sent. Delivery is not confirmed.';

  @override
  String get resetNewPassword => 'Create new password';

  @override
  String get resetSuccess => 'Your password was updated. You can now sign in.';

  @override
  String get roleChooseTitle => 'How will you use this phone?';

  @override
  String get roleChooseBody =>
      'Choose how this phone will work with your MirrorLine account.';

  @override
  String get roleMainPhone => 'Main Phone';

  @override
  String get roleMainBody =>
      'View calls, SMS, and notifications from your Source Phones here.';

  @override
  String get roleSourcePhone => 'Source Phone';

  @override
  String get roleSourceBody =>
      'Forward calls, SMS, and selected app notifications to your Main Phone.';

  @override
  String get roleConfirmTitle => 'Confirm this role';

  @override
  String get roleConfirmMain =>
      'This phone will show activity from your Sources.';

  @override
  String get roleConfirmSource =>
      'This phone will send selected activity to your Main Phone.';

  @override
  String get deviceRegisterTitle => 'Register this device';

  @override
  String get deviceRegisterBody =>
      'MirrorLine will create a server-issued device identity and protected local keys before activating this role.';

  @override
  String get deviceRegisterAction => 'Register this device';

  @override
  String get deviceRegistering => 'Registering this device…';

  @override
  String get deviceRegisterFailed =>
      'This device could not be registered. Try again.';

  @override
  String get actionContinue => 'Continue';

  @override
  String get actionBack => 'Back';

  @override
  String get actionTryAgain => 'Try again';

  @override
  String get actionSignOut => 'Sign out';

  @override
  String get stateOffline =>
      'You’re offline. Check your connection and try again.';

  @override
  String get stateLoading => 'Loading…';
}
