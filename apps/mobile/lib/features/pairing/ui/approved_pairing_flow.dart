import 'package:flutter/material.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// The composition root owns the presenter. Screens invoke only its UI-service
/// methods; no protocol identity or signed material becomes visible text.
class ApprovedPairingFlow extends StatefulWidget {
  const ApprovedPairingFlow({
    required this.presenter,
    required this.onExit,
    required this.onCompleted,
    required this.onManageDevices,
    this.sourceName,
    super.key,
  });
  final PairingFlowPresenter presenter;
  final VoidCallback onExit;
  final VoidCallback onCompleted;
  final VoidCallback onManageDevices;
  final String? sourceName;

  @override
  State<ApprovedPairingFlow> createState() => _ApprovedPairingFlowState();
}

class _ApprovedPairingFlowState extends State<ApprovedPairingFlow> {
  @override
  void initState() {
    super.initState();
    widget.presenter.start();
  }

  @override
  void didUpdateWidget(ApprovedPairingFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presenter != widget.presenter) {
      oldWidget.presenter.stop();
      widget.presenter.start();
    }
  }

  @override
  void dispose() {
    widget.presenter.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.presenter,
    builder: (context, _) {
      final presenter = widget.presenter;
      final role = presenter.isMain ? PairingRole.main : PairingRole.source;
      final name =
          widget.sourceName ??
          approvedText(context, 'Kaynak Telefon', 'Source Phone');
      Future<void> cancel() async {
        if (await presenter.cancel() && mounted) widget.onExit();
      }

      final screen = switch (presenter.destination) {
        PairingDestination.introduction => PairingIntroductionScreen(
          onContinue: presenter.create,
        ),
        PairingDestination.manual => ManualCodeScreen(
          phase: presenter.busy
              ? PairingPhase.submitting
              : presenter.invalidCode
              ? PairingPhase.invalid
              : PairingPhase.active,
          onSubmit: presenter.redeemManual,
          onBack: cancel,
        ),
        PairingDestination.code => MainPairingCodeScreen(
          payload: presenter.qrPayload ?? '',
          code: presenter.transferCode ?? '',
          remaining: presenter.remainingLabel,
          phase: presenter.busy
              ? PairingPhase.refreshing
              : presenter.expired
              ? PairingPhase.expired
              : presenter.expiring
              ? PairingPhase.expiring
              : PairingPhase.active,
          onRefresh: presenter.create,
          onCancel: cancel,
        ),
        PairingDestination.comparison => VerificationComparisonScreen(
          role: role,
          code: presenter.comparison!,
          onMatch: presenter.match,
          onMismatch: presenter.mismatch,
        ),
        PairingDestination.review => ReviewSourceScreen(
          sourceName: name,
          deviceLabel: name,
          submitting: presenter.busy,
          onConfirm: presenter.confirmReview,
        ),
        PairingDestination.completed => PairingSuccessScreen(
          role: role,
          sourceName: name,
          onNext: widget.onCompleted,
        ),
        PairingDestination.capacityLimited => PairingLimitScreen(
          onManage: widget.onManageDevices,
        ),
        PairingDestination.alreadyPaired => AlreadyPairedScreen(
          phase: PairingPhase.connected,
          onRemove: widget.onManageDevices,
        ),
        PairingDestination.failed => PairingFailureScreen(
          phase: presenter.rejected
              ? PairingPhase.rejected
              : presenter.expired
              ? PairingPhase.timedOut
              : PairingPhase.genericFailure,
          onRetry: presenter.isMain ? presenter.create : widget.onExit,
          onCancel: cancel,
          onManage: widget.onManageDevices,
        ),
        PairingDestination.waiting => ApprovedPage(
          title: PairingCopy.of(context).security,
          children: [
            const ApprovedSkeleton(shape: SkeletonShape.devices),
            Text(
              approvedText(
                context,
                'Diğer telefonun doğrulaması bekleniyor.',
                'Waiting for the other phone to verify.',
              ),
            ),
            TextButton(
              onPressed: presenter.busy ? null : presenter.refresh,
              child: Text(
                approvedText(context, 'Tekrar kontrol et', 'Check again'),
              ),
            ),
            TextButton(
              onPressed: presenter.busy ? null : cancel,
              child: Text(PairingCopy.of(context).cancel),
            ),
          ],
        ),
      };
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) cancel();
        },
        child: screen,
      );
    },
  );
}
