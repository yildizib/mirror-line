import 'package:mirrorline/app/localization/locale_preference_store.dart';

/// Preference boundary for the app's locale override.
class LocalePreferenceFacade {
  LocalePreferenceFacade({LocalePreferenceStore? store})
    : _store = store ?? LocalePreferenceStore();

  final LocalePreferenceStore _store;

  Future<String?> read() => _store.read();

  Future<bool> write(String? tag) => _store.write(tag);
}
