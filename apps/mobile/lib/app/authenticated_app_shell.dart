import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/app/primary_app_shell.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/key_lifecycle_screen.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';
import 'package:mirrorline/features/home/ui/home_screen.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller_provider.dart';
import 'package:mirrorline/features/pairing/ui/approved_pairing_flow.dart';
import 'package:mirrorline/features/pairing/ui_service/source_enrollment_pairing_provider.dart';
import 'package:mirrorline/features/permissions/ui/role_permissions_route.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui/history_settings_route.dart';
import 'package:mirrorline/features/sync/ui/relay_test_route.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

Future<bool> _leaveExpiredSession(
  BuildContext context,
  WidgetRef ref,
  AccountResult<Object?> result,
) async {
  if (result is! AccountFailureResult ||
      (result.failure.code != AccountFailureCode.sessionExpired &&
          result.failure.code != AccountFailureCode.deviceRevoked)) {
    return false;
  }
  await ref.read(authenticatedSessionControllerProvider).logout();
  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const PrimaryAppShell()),
      (_) => false,
    );
  }
  return true;
}

/// Signed-in navigation boundary. Home remains the product's primary content,
/// while account security routes are available only after authentication.
class AuthenticatedAppShell extends ConsumerWidget {
  const AuthenticatedAppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep lifecycle scheduling owned by the authenticated session, rather
    // than by whether the security detail route happens to be visible.
    ref.watch(keyLifecycleControllerProvider);
    return HomeScreen(
      onRelayTest: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const RelayTestRoute())),
      onAddSource: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const _MainPairingRoute())),
      onSecurity: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SecurityHubScreen())),
      onPermissions: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const RolePermissionsRoute(isMain: true),
        ),
      ),
      onLogout: () async => openSignOut(context, SettingsRole.main),
      onRoleSettings: (signOut) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _MainSettingsRoute(onSignOut: signOut),
        ),
      ),
    );
  }
}

class _MainSettingsRoute extends StatelessWidget {
  const _MainSettingsRoute({required this.onSignOut});

  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => RoleSettingsScreen(
    role: SettingsRole.main,
    availableDestinations: const {
      SettingsDestination.account,
      SettingsDestination.notifications,
      SettingsDestination.history,
      SettingsDestination.security,
      SettingsDestination.signOut,
    },
    destinationSummaries: {
      SettingsDestination.notifications: approvedText(
        context,
        'Yalnızca cihaz bildirim izni',
        'Device notification permission only',
      ),
    },
    onBack: () => Navigator.of(context).pop(),
    onOpen: (destination) {
      if (destination == SettingsDestination.signOut) {
        onSignOut();
        return;
      }
      final Widget? route = switch (destination) {
        SettingsDestination.account => const SecurityHubScreen(),
        SettingsDestination.notifications => const RolePermissionsRoute(
          isMain: true,
        ),
        SettingsDestination.history => const HistorySettingsRoute(),
        SettingsDestination.security => const KeyLifecycleRoute(),
        _ => null,
      };
      if (route != null) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => route));
      }
    },
  );
}

Future<void> openSignOut(BuildContext context, SettingsRole role) async {
  await Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => SignOutRoute(role: role)));
}

class SignOutRoute extends ConsumerStatefulWidget {
  const SignOutRoute({required this.role, super.key});
  final SettingsRole role;

  @override
  ConsumerState<SignOutRoute> createState() => _SignOutRouteState();
}

class _SignOutRouteState extends ConsumerState<SignOutRoute> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    SignOutOutcome outcome;
    try {
      outcome = await ref
          .read(authenticatedSessionControllerProvider)
          .confirmLogout();
    } catch (_) {
      outcome = SignOutOutcome.localClearFailed;
    }
    if (!mounted) return;
    switch (outcome) {
      case SignOutOutcome.signedOut:
      case SignOutOutcome.remoteUnconfirmed:
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => PrimaryAppShell(
              remoteSignOutUnconfirmed:
                  outcome == SignOutOutcome.remoteUnconfirmed,
            ),
          ),
          (_) => false,
        );
      case SignOutOutcome.localClearFailed:
        setState(() {
          _busy = false;
          _failed = true;
        });
      case SignOutOutcome.superseded:
        Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_failed,
    child: SignOutConfirmationScreen(
      role: widget.role,
      processing: _busy,
      failed: _failed,
      onCancel: () => Navigator.of(context).pop(),
      onConfirm: _confirm,
    ),
  );
}

class _MainPairingRoute extends ConsumerWidget {
  const _MainPairingRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void exit() => Navigator.of(context).pop();
    Widget unavailable() => ApprovedPage(
      title: approvedText(
        context,
        'Eşleştirme kullanılamıyor',
        'Pairing unavailable',
      ),
      onBack: exit,
      children: [
        ApprovedAction(
          label: approvedText(context, 'Yeniden dene', 'Retry'),
          onPressed: () => retryPairingPresenter(ref, isMain: true),
        ),
      ],
    );
    return ref
        .watch(mainPairingPresenterProvider)
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => unavailable(),
          data: (presenter) => presenter == null
              ? unavailable()
              : ApprovedPairingFlow(
                  presenter: presenter,
                  onExit: exit,
                  onCompleted: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => const AccountDevicesRoute(),
                    ),
                  ),
                  onManageDevices: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AccountDevicesRoute(),
                    ),
                  ),
                ),
        );
  }
}

class AccountDevicesRoute extends ConsumerStatefulWidget {
  const AccountDevicesRoute({super.key});

  @override
  ConsumerState<AccountDevicesRoute> createState() =>
      _AccountDevicesRouteState();
}

class _AccountDevicesRouteState extends ConsumerState<AccountDevicesRoute> {
  late Future<List<AccountDevice>?> _devices;

  @override
  void initState() {
    super.initState();
    _devices = ref.read(accountControllerProvider).accountDevices();
  }

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Cihazlar', 'Devices'),
    onBack: () => Navigator.of(context).pop(),
    children: [
      FutureBuilder<List<AccountDevice>?>(
        future: _devices,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const CircularProgressIndicator();
          }
          final devices = snapshot.data;
          if (snapshot.hasError || devices == null) {
            return TextButton(
              onPressed: () => setState(() {
                _devices = ref.read(accountControllerProvider).accountDevices();
              }),
              child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
            );
          }
          if (devices.isEmpty) {
            return Text(approvedText(context, 'Cihaz yok.', 'No devices.'));
          }
          return Column(
            children: [
              for (final device in devices)
                ListTile(
                  title: Text(
                    device.displayName.trim().isEmpty ||
                            devices.any(
                              (other) =>
                                  other.deviceId == device.displayName.trim(),
                            )
                        ? approvedText(context, 'Telefon', 'Phone')
                        : device.displayName.trim(),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class SecurityHubScreen extends StatelessWidget {
  const SecurityHubScreen({super.key});

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Güvenlik', 'Security'),
    onBack: () => Navigator.of(context).pop(),
    children: [
      ApprovedAction(
        label: approvedText(context, 'Güvenlik etkinliği', 'Security activity'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SecurityActivityRoute()),
        ),
      ),
      ApprovedAction(
        label: approvedText(context, 'Etkin oturumlar', 'Active sessions'),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SessionHistoryRoute())),
      ),
      ApprovedAction(
        label: approvedText(
          context,
          'Anahtarlar ve eşitleme',
          'Keys and sync security',
        ),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const KeyLifecycleRoute())),
      ),
    ],
  );
}

class SessionHistoryRoute extends ConsumerStatefulWidget {
  const SessionHistoryRoute({super.key});

  @override
  ConsumerState<SessionHistoryRoute> createState() =>
      _SessionHistoryRouteState();
}

class _SessionHistoryRouteState extends ConsumerState<SessionHistoryRoute> {
  var _loading = true;
  var _failed = false;
  var _lastLoginUnavailable = false;
  Map<String, String> _deviceLabels = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final result = await ref
        .read(accountControllerProvider)
        .loadSessionHistory(activeOnly: false, append: append);
    if (!mounted) return;
    if (await _leaveExpiredSession(context, ref, result) || !mounted) return;
    final login = await ref.read(accountControllerProvider).loadLastLogin();
    if (!mounted) return;
    if (await _leaveExpiredSession(context, ref, login) || !mounted) return;
    final devices = result is AccountSuccess<AccountPage<AccountSession>>
        ? await ref.read(accountControllerProvider).accountDevices()
        : null;
    if (!mounted) return;
    setState(() {
      _deviceLabels = {
        for (final device in devices ?? const <AccountDevice>[])
          if (device.displayName.trim().isNotEmpty &&
              device.displayName != device.deviceId)
            device.deviceId: device.displayName,
      };
      _loading = false;
      _failed = result is! AccountSuccess<AccountPage<AccountSession>>;
      _lastLoginUnavailable = login is! AccountSuccess<AccountLastLogin>;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.read(accountControllerProvider).state;
    return ActiveSessionsScreen(
      state: _loading
          ? SecurityListState.loading
          : _failed
          ? SecurityListState.failed
          : state.sessions.isEmpty
          ? SecurityListState.empty
          : SecurityListState.populated,
      sessions: state.sessions
          .map(
            (session) => _sessionPresentation(
              context,
              session,
              _deviceLabels[session.deviceId],
            ),
          )
          .toList(growable: false),
      lastLogin: state.lastLogin?.occurredAt,
      lastLoginUnavailable: _lastLoginUnavailable,
      onSession: (index) async {
        final session = state.sessions[index];
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SessionDetailRoute(
              session: session,
              deviceLabel: _deviceLabels[session.deviceId],
            ),
          ),
        );
        if (mounted) await _load();
      },
      onRetry: _load,
      onMore: state.sessionNextCursor == null || _loading
          ? null
          : () => _load(append: true),
      onBack: () => Navigator.of(context).pop(),
    );
  }
}

SessionPresentation _sessionPresentation(
  BuildContext context,
  AccountSession session,
  String? deviceLabel,
) => SessionPresentation(
  label: deviceLabel ?? approvedText(context, 'Telefon', 'Phone'),
  lastLogin: session.issuedAt,
  status: switch (session.status.toUpperCase()) {
    'ACTIVE' when session.current => SessionPresentationStatus.current,
    'REVOKED' || 'ENDED' || 'EXPIRED' => SessionPresentationStatus.revoked,
    _ => SessionPresentationStatus.active,
  },
);

class SessionDetailRoute extends ConsumerStatefulWidget {
  const SessionDetailRoute({
    required this.session,
    this.deviceLabel,
    super.key,
  });
  final AccountSession session;
  final String? deviceLabel;

  @override
  ConsumerState<SessionDetailRoute> createState() => _SessionDetailRouteState();
}

class _SessionDetailRouteState extends ConsumerState<SessionDetailRoute> {
  late AccountSession _session = widget.session;
  var _busy = true;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await ref
        .read(accountControllerProvider)
        .loadSessionDetail(widget.session.sessionId);
    if (!mounted) return;
    if (await _leaveExpiredSession(context, ref, result) || !mounted) return;
    setState(() {
      _busy = false;
      _failed = result is! AccountSuccess<AccountSession>;
      if (result case AccountSuccess<AccountSession>(value: final session)) {
        _session = session;
      }
    });
  }

  Future<void> _revoke() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final result = await ref
        .read(accountControllerProvider)
        .revokeSession(_session.sessionId);
    if (!mounted) return;
    if (await _leaveExpiredSession(context, ref, result) || !mounted) return;
    if (result is AccountSuccess<void>) {
      if (_session.current && _session.status == 'ACTIVE') {
        await ref.read(authenticatedSessionControllerProvider).logout();
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const PrimaryAppShell()),
            (_) => false,
          );
        }
        return;
      }
      await _load();
    } else {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SessionDetailScreen(
    session: _sessionPresentation(context, _session, widget.deviceLabel),
    processing: _busy,
    failed: _failed,
    onRevoke: _revoke,
    onBack: () => Navigator.of(context).pop(),
  );
}

class SecurityActivityRoute extends ConsumerStatefulWidget {
  const SecurityActivityRoute({super.key});

  @override
  ConsumerState<SecurityActivityRoute> createState() =>
      _SecurityActivityRouteState();
}

class _SecurityActivityRouteState extends ConsumerState<SecurityActivityRoute> {
  var _loading = true;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final result = await ref
        .read(accountControllerProvider)
        .loadSecurityAudit(append: append);
    if (!mounted) return;
    if (await _leaveExpiredSession(context, ref, result) || !mounted) return;
    setState(() {
      _loading = false;
      _failed = result is! AccountSuccess<AccountPage<AccountAuditEvent>>;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.read(accountControllerProvider).state;
    final events = state.auditEvents;
    return SecurityActivityScreen(
      state: _loading
          ? SecurityListState.loading
          : _failed
          ? SecurityListState.failed
          : events.isEmpty
          ? SecurityListState.empty
          : SecurityListState.populated,
      events: events
          .map((event) {
            final kind = event.result != 'SUCCESS'
                ? switch (event.eventType) {
                    'PAIRING_PROOF_REJECTED' ||
                    'PAIRING_FAILURE' ||
                    'PAIRING_CONFIRMATION' =>
                      SecurityActivityKind.pairingRejected,
                    _ => SecurityActivityKind.securityCheck,
                  }
                : switch (event.eventType) {
                    'LOGIN' || 'SESSION_CREATED' => SecurityActivityKind.signIn,
                    'SESSION_ENDED' ||
                    'SESSION_LOGOUT' ||
                    'SESSION_REVOKED' => SecurityActivityKind.signOut,
                    'DEVICE_REGISTERED' =>
                      SecurityActivityKind.deviceRegistered,
                    'DEVICE_REVOKED' => SecurityActivityKind.deviceRemoved,
                    'PAIRING_COMPLETED' || 'PAIRING_COMPLETION' =>
                      SecurityActivityKind.pairingCompleted,
                    'KEY_ROTATION_ACTIVATED' =>
                      SecurityActivityKind.keysUpdated,
                    _ => SecurityActivityKind.securityCheck,
                  };
            return SecurityActivityPresentation(
              kind: kind,
              occurredAt: event.occurredAt,
              reasonCode: event.reasonCode,
              correlationId: event.correlationId,
            );
          })
          .toList(growable: false),
      onRetry: _load,
      onMore: state.auditNextCursor == null || _loading
          ? null
          : () => _load(append: true),
      onBack: () => Navigator.of(context).pop(),
    );
  }
}

class KeyLifecycleRoute extends ConsumerWidget {
  const KeyLifecycleRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(keyLifecycleControllerProvider)
      .when(
        loading: () => ApprovedPage(
          title: approvedText(
            context,
            'Anahtarlar ve eşitleme',
            'Keys and sync security',
          ),
          onBack: () => Navigator.of(context).pop(),
          children: const [ApprovedSkeleton(shape: SkeletonShape.devices)],
        ),
        error: (_, _) => ApprovedPage(
          title: approvedText(
            context,
            'Anahtarlar ve eşitleme',
            'Keys and sync security',
          ),
          onBack: () => Navigator.of(context).pop(),
          children: [
            Text(
              approvedText(
                context,
                'Güvenlik durumu alınamadı.',
                'Security status could not be loaded.',
              ),
            ),
          ],
        ),
        data: (controller) => controller == null
            ? ApprovedPage(
                title: approvedText(
                  context,
                  'Anahtarlar ve eşitleme',
                  'Keys and sync security',
                ),
                onBack: () => Navigator.of(context).pop(),
                children: [
                  Text(
                    approvedText(
                      context,
                      'Güvenlik durumu kullanılamıyor.',
                      'Security status is unavailable.',
                    ),
                  ),
                ],
              )
            : KeyLifecycleScreen(
                controller: controller,
                onBack: () => Navigator.of(context).pop(),
              ),
      );
}
