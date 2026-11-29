import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/localization/locale_preference_facade.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

/// Holds the app's current locale and lets the user override the system
/// language from Settings. Persists the choice in SharedPreferences.
///
/// On first launch (no saved preference) the platform's locale is used.
/// When the user picks a language explicitly we store its BCP-47 tag;
/// passing `null` clears the override and falls back to the system locale.
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>((ref) {
  return LocaleNotifier();
});

class LocaleNotifier extends StateNotifier<Locale?> {
  LocaleNotifier({
    Future<String?> Function()? readLocale,
    Future<bool> Function(String?)? writeLocale,
  }) : _readLocale = readLocale ?? _preferences.read,
       _writeLocale = writeLocale ?? _preferences.write,
       super(null) {
    _load();
  }

  static final _preferences = LocalePreferenceFacade();
  final Future<String?> Function() _readLocale;
  final Future<bool> Function(String?) _writeLocale;
  Future<void> _writes = Future.value();
  bool _hasPersistedSelection = false;
  bool _loadComplete = false;
  Locale? _loadedLocale;
  int _pendingSelections = 0;

  /// All locales the app ships translations for. Keep in sync with the
  /// ARB files under lib/l10n.
  static const supportedLocales = [Locale('tr'), Locale('en')];

  /// Default fallback when neither the saved preference nor the platform
  /// locale is in [supportedLocales].
  static const fallback = Locale('tr');

  Future<void> _load() async {
    try {
      final tag = await _readLocale();
      _loadedLocale = tag == null ? null : _parseTag(tag);
    } catch (_) {
      // A missing, malformed, or unreadable preference follows the system.
    }
    _loadComplete = true;
    _publishLoadedLocale();
  }

  void _publishLoadedLocale() {
    if (mounted &&
        _loadComplete &&
        !_hasPersistedSelection &&
        _pendingSelections == 0) {
      state = _loadedLocale;
    }
  }

  /// Persist a manual language choice. Pass `null` to clear it and go
  /// back to following the system locale.
  Future<bool> set(Locale? locale) {
    if (!mounted) return Future.value(false);
    final normalized = locale == null ? null : _supported(locale);
    if (locale != null && normalized == null) return Future.value(false);
    _pendingSelections++;
    final result = _writes.then((_) async {
      var saved = false;
      try {
        if (mounted) {
          saved = await _writeLocale(normalized?.toLanguageTag());
          if (saved) {
            _hasPersistedSelection = true;
            if (mounted) state = normalized;
          }
        }
      } catch (_) {
        // Retain the last successfully persisted choice.
      } finally {
        _pendingSelections--;
        _publishLoadedLocale();
      }
      return saved;
    });
    _writes = result.then((_) {});
    return result;
  }

  /// Resolve the locale actually used for localization delegates: the
  /// user's explicit choice if set, else the platform locale if it's one
  /// we support, else the fallback.
  Locale resolve(Iterable<Locale> systemLocales) {
    final explicit = state;
    if (explicit != null) return explicit;
    return resolveSystem(systemLocales);
  }

  /// Same matching rule as [resolve], minus the explicit-override check --
  /// shared with [appL10n], which needs it outside the widget tree.
  static Locale resolveSystem(Iterable<Locale> systemLocales) {
    for (final sys in systemLocales) {
      final supported = _supported(sys);
      if (supported != null) return supported;
    }
    return fallback;
  }

  static Locale? _supported(Locale locale) {
    for (final supported in supportedLocales) {
      if (locale.languageCode.toLowerCase() == supported.languageCode) {
        return supported;
      }
    }
    return null;
  }

  static Locale? _parseTag(String tag) {
    if (!RegExp(r'^[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*$').hasMatch(tag)) {
      return null;
    }
    return _supported(Locale(tag.split('-').first));
  }
}

/// Resolves [AppLocalizations] outside the widget tree -- background
/// handlers (CallEventHandler/SmsEventHandler building notification text)
/// and providers (call/SMS grouping) that have a [Ref] but no
/// [BuildContext]. Follows the same locale-resolution rule as the widget
/// tree's [LocalizationsDelegate] (see [LocaleNotifier.resolve]).
AppLocalizations appL10n(Ref ref) {
  final explicit = ref.read(localeProvider);
  final locale =
      explicit ??
      LocaleNotifier.resolveSystem(PlatformDispatcher.instance.locales);
  return lookupAppLocalizations(locale);
}
