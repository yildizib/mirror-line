import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';

class MirrorLineApp extends ConsumerWidget {
  const MirrorLineApp({this.initialization, super.key});

  /// Completion of the real, best-effort local startup work.
  final Future<void>? initialization;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedLocale = ref.watch(localeProvider);
    final themeMode = ref.watch(appearanceModeProvider);

    return FutureBuilder<void>(
      future: initialization,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        return Consumer(
          builder: (context, ref, _) {
            if (!waiting) ref.watch(replayRetentionProvider);
            return MaterialApp(
              title: 'MirrorLine',
              debugShowCheckedModeBanner: false,
              theme: buildMirrorLineTheme(Brightness.light),
              darkTheme: buildMirrorLineTheme(Brightness.dark),
              themeMode: themeMode,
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
              home: waiting
                  ? _PendingStartup(key: ObjectKey(initialization))
                  : const PrimaryAppShell(),
            );
          },
        );
      },
    );
  }
}

class _PendingStartup extends StatefulWidget {
  const _PendingStartup({super.key});

  @override
  State<_PendingStartup> createState() => _PendingStartupState();
}

class _PendingStartupState extends State<_PendingStartup> {
  bool _slow = false;
  late final Timer _slowTimer;

  @override
  void initState() {
    super.initState();
    _slowTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _slowTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AccountLaunchScreen(slow: _slow);
}
