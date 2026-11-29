import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// macOS builds without a provisioning profile use the app's standard
/// Keychain. Signed builds with existing data-protection keys must preserve
/// their signing and explicitly select that Keychain.
const macOsKeychainOptions = MacOsOptions(
  usesDataProtectionKeychain: bool.fromEnvironment(
    'MACOS_DATA_PROTECTION_KEYCHAIN',
  ),
);

FlutterSecureStorage get platformSecureStorage => const FlutterSecureStorage(
  aOptions: AndroidOptions(),
  mOptions: macOsKeychainOptions,
);
