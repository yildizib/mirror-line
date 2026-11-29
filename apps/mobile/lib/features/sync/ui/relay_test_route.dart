import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/ui/relay_test_screen.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Watching the auto-disposed provider limits consent and data to this route.
class RelayTestRoute extends ConsumerStatefulWidget {
  const RelayTestRoute({super.key});

  @override
  ConsumerState<RelayTestRoute> createState() => _RelayTestRouteState();
}

class _RelayTestRouteState extends ConsumerState<RelayTestRoute>
    with WidgetsBindingObserver {
  RelayTestController? _controller;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _withdraw() => _controller?.setConsent(false);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (!foreground) _withdraw();
    if (mounted) setState(() => _foreground = foreground);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _withdraw();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void back() {
      _withdraw();
      Navigator.of(context).pop();
    }

    Widget unavailable() => ApprovedPage(
      title: approvedText(context, 'Bağlantı testi', 'Relay test'),
      onBack: back,
      children: [
        Text(
          approvedText(context, 'Test kullanılamıyor.', 'Test unavailable.'),
        ),
        TextButton(
          onPressed: () => ref.invalidate(relayTestControllerProvider),
          child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
        ),
      ],
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _withdraw();
      },
      child: ref
          .watch(relayTestControllerProvider)
          .when(
            skipLoadingOnRefresh: false,
            skipLoadingOnReload: false,
            loading: () => ApprovedPage(
              title: approvedText(context, 'Bağlantı testi', 'Relay test'),
              onBack: back,
              children: const [CircularProgressIndicator()],
            ),
            error: (_, _) => unavailable(),
            data: (controller) {
              if (controller == null) return unavailable();
              _controller = controller;
              return ListenableBuilder(
                listenable: controller,
                builder: (context, _) => RelayTestScreen(
                  peers: [
                    for (final peer in controller.peers)
                      RelayTestPeerPresentation(
                        value: peer.deviceId,
                        label:
                            peer.name.trim().isEmpty ||
                                peer.name == 'Device' ||
                                controller.peers.any(
                                  (other) =>
                                      other.deviceId.isNotEmpty &&
                                      peer.name.contains(other.deviceId),
                                ) ||
                                RegExp(
                                  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
                                ).hasMatch(peer.name)
                            ? approvedText(context, 'Telefon', 'Phone')
                            : peer.name,
                      ),
                  ],
                  selectedPeer: controller.selectedPeerId,
                  enabled: controller.consent,
                  busy: controller.busy,
                  available: _foreground,
                  problem: switch (controller.error) {
                    RelayTestError.unavailable => RelayTestProblem.unavailable,
                    RelayTestError.sessionExpired =>
                      RelayTestProblem.sessionExpired,
                    RelayTestError.countsUnavailable =>
                      RelayTestProblem.countsUnavailable,
                    RelayTestError.keyOrPeerBlocked => RelayTestProblem.blocked,
                    null => null,
                  },
                  result: switch (controller.status) {
                    RelayTestStatus.sent => RelayTestResult.sent,
                    RelayTestStatus.retried => RelayTestResult.retried,
                    RelayTestStatus.checked => RelayTestResult.checked,
                    null => null,
                  },
                  countsAvailable: controller.countsAvailable,
                  queued: controller.counts.queued,
                  accepted: controller.counts.accepted,
                  received: controller.counts.received,
                  uncertain: controller.counts.uncertain,
                  onSelectPeer: controller.selectPeer,
                  onConsent: (value) {
                    if (!value || _foreground) controller.setConsent(value);
                  },
                  onSend: controller.sendTest,
                  onCheck: controller.checkNow,
                  onRetry: controller.retry,
                  onRefresh: controller.refresh,
                  onRefreshCounts: controller.refreshCounts,
                  onBack: back,
                ),
              );
            },
          ),
    );
  }
}
