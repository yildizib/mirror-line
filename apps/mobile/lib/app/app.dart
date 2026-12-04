import 'package:mirrorline/features/sync/ui_service/foreground_sms_ingress_controller.dart';
import 'package:mirrorline/features/sync/ui_service/main_observation_foreground_controller.dart';
import 'package:mirrorline/features/sync/ui_service/native_event_ingress_controller.dart';
import 'dart:async';

import 'package:mirrorline/features/permissions/ui_service/source_purpose_consent_controller.dart';

import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/localization/locale_service.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/core/config/server_config.dart';
import 'package:mirrorline/core/services/incoming_uri_source.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';
import 'package:mirrorline/features/account/ui/account_action_screen.dart';
import 'package:mirrorline/features/account/ui/forgot_password_route.dart';
import 'package:mirrorline/features/account/ui/startup_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/settings/ui_service/appearance_preference_controller.dart';
import 'package:mirrorline/features/sync/ui_service/replay_retention_provider.dart';

final incomingUriSourceProvider = Provider<IncomingUriSource>(
  (_) => PlatformIncomingUriSource(),
);

class MirrorLineApp extends ConsumerStatefulWidget {
  const MirrorLineApp({this.initialization, super.key});

  /// Completion of the real, best-effort local startup work.
  final Future<void>? initialization;

  @override
  ConsumerState<MirrorLineApp> createState() => _MirrorLineAppState();
}

class _MirrorLineAppState extends ConsumerState<MirrorLineApp>
    with WidgetsBindingObserver {
  StreamSubscription<int>? _consentSessionSubscription;
  late final SourcePurposeConsentController _purposeConsent;
  late final NativeEventIngressController _nativeIngress;
  late final Object _nativeIngressOwner;
  late final ForegroundSmsIngressController _smsIngress;
  late final MainObservationForegroundController _mainObservation;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _purposeConsent.foreground(state == AppLifecycleState.resumed);
    _smsIngress.foreground(state == AppLifecycleState.resumed);
    _mainObservation.foreground(state == AppLifecycleState.resumed);
  }

  final _navigator = GlobalKey<NavigatorState>();
  WeakReference<PrimaryAppShellState>? _primaryShell;
  StreamSubscription<Uri>? _uriSubscription;
  StreamSubscription<AccountUiState>? _accountSubscription;
  AccountActionLink? _pendingLink;
  AccountActionLink? _activeLink;
  bool _ready = false;
  bool _scheduled = false;

  void _shellChanged(PrimaryAppShellState shell) {
    _primaryShell = WeakReference(shell);
    _scheduleOpen();
  }

  PrimaryAppShellState? get _mountedShell {
    final shell = _primaryShell?.target;
    return shell?.mounted == true ? shell : null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nativeIngress = ref.read(nativeEventIngressControllerProvider);
    _nativeIngressOwner = _nativeIngress.start();
    _purposeConsent = ref.read(sourcePurposeConsentControllerProvider);
    _smsIngress = ref.read(foregroundSmsIngressControllerProvider);
    _mainObservation = ref.read(mainObservationForegroundControllerProvider);
    _purposeConsent.foreground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    _smsIngress.foreground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    _mainObservation.foreground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    _consentSessionSubscription = ref
        .read(accountControllerProvider)
        .accountTransitions
        .listen((_) => _purposeConsent.sessionChanged());
    final source = ref.read(incomingUriSourceProvider);
    _uriSubscription = source.uriStream.listen(
      _acceptUri,
      onError: (Object _) {},
    );
    unawaited(_readInitialUri(source));
  }

  Future<void> _readInitialUri(IncomingUriSource source) async {
    try {
      final uri = await source.initialUri();
      if (uri != null) _acceptUri(uri);
    } catch (_) {
      // Native link reception is optional; manual code entry remains available.
    }
  }

  void _acceptUri(Uri uri) {
    if (!mounted) return;
    final link = AccountActionLink.parse(
      uri,
      serverOrigin: ServerConfig.baseUri,
    );
    if (link == null ||
        link.matches(_activeLink) ||
        link.matches(_pendingLink)) {
      return;
    }
    _accountSubscription ??= ref
        .read(accountControllerProvider)
        .stateChanges
        .listen((_) => _scheduleOpen());
    _pendingLink = link;
    _scheduleOpen();
  }

  void _scheduleOpen() {
    if (!mounted ||
        !_ready ||
        _scheduled ||
        _pendingLink == null ||
        _activeLink != null) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final navigator = _navigator.currentState;
      final link = _pendingLink;
      final shell = _mountedShell;
      if (navigator == null ||
          link == null ||
          _activeLink != null ||
          ref.read(accountControllerProvider).state.isWorking ||
          (shell != null &&
              shell.accountNavigationBusy &&
              ModalRoute.of(shell.context)?.isCurrent == true)) {
        return;
      }
      _pendingLink = null;
      _activeLink = link;
      unawaited(_openLink(navigator, link));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openLink(
    NavigatorState navigator,
    AccountActionLink link,
  ) async {
    Future<void>? recoveryRoute;
    try {
      final completed = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (context) => AccountActionScreen(
            kind: link.kind,
            initialToken: link.token,
            onRequestNewResetLink: () {
              recoveryRoute = navigator.pushReplacement<void, bool>(
                MaterialPageRoute<void>(
                  builder: (_) => const ForgotPasswordRoute(),
                ),
              );
            },
            onComplete: () {
              if (ModalRoute.of(context)?.isCurrent == true) {
                Navigator.of(context).pop(true);
              }
            },
          ),
        ),
      );
      final route = recoveryRoute;
      if (route != null) await route;
      if (!mounted || completed != true) return;
      final shell = _mountedShell;
      if (shell != null &&
          shell.canReturnToSignIn &&
          ModalRoute.of(shell.context)?.isActive == true) {
        shell.returnToSignInAfterAccountAction();
        navigator.popUntil((route) => route.isFirst);
      }
    } finally {
      _activeLink = null;
      _scheduleOpen();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _smsIngress.foreground(false);
    _mainObservation.foreground(false);
    _nativeIngress.stop(_nativeIngressOwner);
    _consentSessionSubscription?.cancel();
    _purposeConsent.foreground(false);
    unawaited(_uriSubscription?.cancel());
    unawaited(_accountSubscription?.cancel());
    _pendingLink = null;
    _activeLink = null;
    _primaryShell = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final savedLocale = ref.watch(localeProvider);
    final themeMode = ref.watch(appearanceModeProvider);

    return FutureBuilder<void>(
      future: widget.initialization,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        _ready = !waiting;
        _scheduleOpen();
        return Consumer(
          builder: (context, ref, _) {
            if (!waiting) ref.watch(replayRetentionProvider);
            return MaterialApp(
              navigatorKey: _navigator,
              builder: (context, child) => PrimaryShellNavigationScope(
                onChanged: _shellChanged,
                child: child!,
              ),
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
                  ? _PendingStartup(key: ObjectKey(widget.initialization))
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
