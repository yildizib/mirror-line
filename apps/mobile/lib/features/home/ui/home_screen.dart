import 'package:flutter/material.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/calls/ui/calls_screen.dart';
import 'package:mirrorline/features/sync/ui/widgets/connection_banner.dart';
import 'package:mirrorline/features/home/ui/home_feed_screen.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_group_provider.dart';
import 'package:mirrorline/features/notifications/ui/notification_group_detail_screen.dart';
import 'package:mirrorline/features/notifications/ui/notifications_screen.dart';
import 'package:mirrorline/features/settings/ui/settings_screen.dart';
import 'package:mirrorline/features/sms/ui/sms_screen.dart';
import 'package:mirrorline/features/sms/ui/sms_thread_screen.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/features/notifications/ui_service/notification_navigation_service.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    this.onSecurity,
    this.onLogout,
    this.onAddSource,
    this.onRelayTest,
    super.key,
  });

  final VoidCallback? onSecurity;
  final Future<void> Function()? onLogout;
  final VoidCallback? onAddSource;
  final VoidCallback? onRelayTest;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedIndex = 0;
  final PermissionGateway _permissions = const SystemPermissionGateway();
  final NotificationNavigationGateway _navigation =
      const NotificationRouterGateway();

  final _pages = const [
    HomeFeedScreen(),
    CallsScreen(),
    SmsScreen(),
    NotificationsScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // Requested here (after the home page's first frame), not at app
    // launch, so the splash screen and home UI are visible before any
    // system permission dialog appears.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _permissions.requestNotifications();
      } catch (e) {
        Logger().e('Notification permission request failed: $e');
      }
      _consumePendingNavRequest();
    });
    // A notification tap may arrive at any time, not just during the first
    // frame -- listen for the lifetime of this screen.
    _navigation.requests.addListener(_handleNavRequest);
  }

  @override
  void dispose() {
    _navigation.requests.removeListener(_handleNavRequest);
    super.dispose();
  }

  void _handleNavRequest() {
    final req = _navigation.requests.value;
    if (req == null) return;
    _navigation.consume();

    final payload = req.payload;
    switch (payload.type) {
      case 'call':
        setState(() => _selectedIndex = 1);
        break;
      case 'sms':
        setState(() => _selectedIndex = 2);
        if (payload.address != null && payload.address!.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SmsThreadScreen(address: payload.address!),
              ),
            );
          });
        }
        break;
      case 'mirrored_notification':
        setState(() => _selectedIndex = 3);
        final eventId = payload.id;
        if (eventId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final events = ref.read(notificationFacadeProvider);
            NotificationEvent? match;
            for (final e in events) {
              if (e.id == eventId) {
                match = e;
                break;
              }
            }
            if (match == null) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NotificationGroupDetailScreen(
                  packageName: match!.packageName,
                ),
              ),
            );
          });
        }
        break;
    }
  }

  void _consumePendingNavRequest() {
    // A tap that happened before this screen existed is still sitting in
    // the router; process it now that we have a context to navigate with.
    if (_navigation.requests.value != null) {
      _handleNavRequest();
    }
  }

  /// Localized title for the active tab, shown in the shared AppBar
  /// instead of a generic app title for every tab.
  String _tabTitle(AppLocalizations l, int index) => switch (index) {
    0 => l.navHome,
    1 => l.navCalls,
    2 => l.navSms,
    3 => l.navNotifications,
    4 => l.navSettings,
    _ => l.appTitle,
  };

  @override
  Widget build(BuildContext context) {
    final isConnected = ref.watch(syncFacadeProvider);
    final theme = Theme.of(context);
    final status = theme.status;
    final l = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_tabTitle(l, _selectedIndex)),
            const SizedBox(width: AppSpacing.sm),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isConnected
                    ? status.success
                    : theme.colorScheme.outlineVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (widget.onRelayTest != null)
            IconButton(
              tooltip: approvedText(context, 'Bağlantı testi', 'Relay test'),
              onPressed: widget.onRelayTest,
              icon: const Icon(Icons.sync_alt),
            ),
          if (widget.onAddSource != null)
            IconButton(
              tooltip: approvedText(
                context,
                'Kaynak Telefon ekle',
                'Add Source Phone',
              ),
              onPressed: widget.onAddSource,
              icon: const Icon(Icons.add_link),
            ),
          if (widget.onSecurity != null)
            IconButton(
              tooltip: approvedText(context, 'Güvenlik', 'Security'),
              onPressed: widget.onSecurity,
              icon: const Icon(Icons.security_outlined),
            ),
          if (widget.onLogout != null)
            IconButton(
              tooltip: l.actionSignOut,
              onPressed: () => widget.onLogout!(),
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: Column(
        children: [
          ConnectionBanner(isConnected: isConnected),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: _pages),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: l.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.call_outlined),
            selectedIcon: const Icon(Icons.call_rounded),
            label: l.navCalls,
          ),
          NavigationDestination(
            icon: const Icon(Icons.message_outlined),
            selectedIcon: const Icon(Icons.message_rounded),
            label: l.navSms,
          ),
          NavigationDestination(
            icon: const Icon(Icons.notifications_outlined),
            selectedIcon: const Icon(Icons.notifications_rounded),
            label: l.navNotifications,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: l.navSettings,
          ),
        ],
      ),
    );
  }
}
