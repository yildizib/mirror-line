import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';

class MirrorLineApp extends ConsumerWidget {
  const MirrorLineApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedLocale = ref.watch(localeProvider);
    ref.watch(replayRetentionProvider);

    return MaterialApp(
      title: 'MirrorLine',
      debugShowCheckedModeBanner: false,
      theme: buildMirrorLineTheme(Brightness.light),
      darkTheme: buildMirrorLineTheme(Brightness.dark),
      themeMode: ref.watch(appearanceModeProvider),
      locale: savedLocale,
      localeListResolutionCallback: (locales, _) =>
          LocaleNotifier.resolveSystem(locales ?? const []),
      supportedLocales: LocaleNotifier.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const PrimaryAppShell(),
    );
  }
}
