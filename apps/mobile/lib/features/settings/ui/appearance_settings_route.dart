import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Main-device appearance settings, backed by the saved theme preference.
class AppearanceSettingsRoute extends ConsumerStatefulWidget {
  const AppearanceSettingsRoute({super.key});

  @override
  ConsumerState<AppearanceSettingsRoute> createState() =>
      _AppearanceSettingsRouteState();
}

class _AppearanceSettingsRouteState
    extends ConsumerState<AppearanceSettingsRoute> {
  bool _pending = false;
  ThemeMode? _failedMode;
  Object? _failureToken;

  Future<void> _select(ThemeMode mode) async {
    if (!mounted || _pending) return;
    setState(() {
      _pending = true;
      _failedMode = null;
      _failureToken = null;
    });
    var saved = false;
    try {
      saved = await ref.read(appearanceModeProvider.notifier).set(mode);
    } catch (_) {
      // Keep the last saved selection visible on failure.
    }
    if (!mounted) return;
    setState(() {
      _pending = false;
      _failedMode = saved ? null : mode;
      _failureToken = saved ? null : Object();
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(appearanceModeProvider);
    final failedMode = _failedMode;
    final failureToken = _failureToken;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final choices = {
      ThemeMode.system: approvedText(context, 'Sistem', 'System'),
      ThemeMode.light: approvedText(context, 'Açık', 'Light'),
      ThemeMode.dark: approvedText(context, 'Koyu', 'Dark'),
    };
    return ApprovedPage(
      title: SettingsDestination.privacy.title(context),
      onBack: () => Navigator.of(context).pop(),
      children: [
        SettingsNavigationRow(
          title: approvedText(context, 'Önizlemeleri gizle', 'Hide previews'),
          icon: Icons.visibility_off_outlined,
          summary: approvedText(
            context,
            'Burada kullanılamıyor.',
            'Unavailable here.',
          ),
          onTap: null,
        ),
        const SizedBox(height: 24),
        Text(
          approvedText(context, 'Görünüm', 'Appearance'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          isDark
              ? approvedText(
                  context,
                  'Şu an: Koyu tema',
                  'Currently: Dark theme',
                )
              : approvedText(
                  context,
                  'Şu an: Açık tema',
                  'Currently: Light theme',
                ),
        ),
        for (final entry in choices.entries)
          MergeSemantics(
            child: Semantics(
              label: _pending ? entry.value : null,
              checked: selected == entry.key,
              inMutuallyExclusiveGroup: true,
              enabled: _pending ? false : null,
              child: ExcludeSemantics(
                excluding: _pending,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  title: Text(entry.value),
                  selected: selected == entry.key,
                  trailing: selected == entry.key
                      ? const Icon(Icons.check)
                      : null,
                  onTap: _pending ? null : () => _select(entry.key),
                ),
              ),
            ),
          ),
        if (_pending)
          Semantics(
            liveRegion: true,
            child: Text(approvedText(context, 'Kaydediliyor…', 'Saving…')),
          ),
        if (failedMode != null)
          RecoveryNotice(
            message: approvedText(
              context,
              'Görünüm tercihi kaydedilemedi.',
              'Couldn’t save the appearance preference.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: () {
              if (!mounted || _failureToken != failureToken) return;
              _select(failedMode);
            },
          ),
      ],
    );
  }
}
