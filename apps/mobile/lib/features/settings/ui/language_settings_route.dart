import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';

/// Connects the approved language presentation to the persisted preference.
class LanguageSettingsRoute extends ConsumerStatefulWidget {
  const LanguageSettingsRoute({super.key});

  @override
  ConsumerState<LanguageSettingsRoute> createState() =>
      _LanguageSettingsRouteState();
}

class _LanguageSettingsRouteState extends ConsumerState<LanguageSettingsRoute> {
  bool _pending = false;
  String? _failedLanguage;
  Object? _failureToken;

  Future<void> _select(String language) async {
    if (!mounted || _pending || (language != 'en' && language != 'tr')) {
      return;
    }
    setState(() {
      _pending = true;
      _failedLanguage = null;
      _failureToken = null;
    });
    var saved = false;
    try {
      saved = await ref.read(localeProvider.notifier).set(Locale(language));
    } catch (_) {
      // A failed persistence operation must not be presented as successful.
    }
    if (!mounted) return;
    setState(() {
      _pending = false;
      _failedLanguage = saved ? null : language;
      _failureToken = saved ? null : Object();
    });
  }

  @override
  Widget build(BuildContext context) {
    final failedLanguage = _failedLanguage;
    final failureToken = _failureToken;
    return LanguageSettingsScreen(
      language: Localizations.localeOf(context).languageCode,
      onChanged: _select,
      onBack: () => Navigator.of(context).pop(),
      pending: _pending,
      onRetry: failedLanguage == null
          ? null
          : () {
              if (!mounted || _failureToken != failureToken) return;
              _select(failedLanguage);
            },
    );
  }
}
