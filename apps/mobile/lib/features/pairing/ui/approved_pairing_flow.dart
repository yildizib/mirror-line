import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

typedef PairingScannerBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onDetected);

/// The composition root owns the presenter. Screens invoke only its UI-service
/// methods; no protocol identity or signed material becomes visible text.
class ApprovedPairingFlow extends StatefulWidget {
  const ApprovedPairingFlow({
    required this.presenter,
    required this.onExit,
    required this.onCompleted,
    required this.onManageDevices,
    this.sourceName,
    this.scannerBuilder,
    super.key,
  });
  final PairingFlowPresenter presenter;
  final VoidCallback onExit;
  final VoidCallback onCompleted;
  final VoidCallback onManageDevices;
  final String? sourceName;
  final PairingScannerBuilder? scannerBuilder;

  @override
  State<ApprovedPairingFlow> createState() => _ApprovedPairingFlowState();
}

class _ApprovedPairingFlowState extends State<ApprovedPairingFlow> {
  bool _scanning = false;
  bool _scanLocked = false;
  bool _invalidScan = false;

  Future<void> _detected(String raw) async {
    if (!mounted || !_scanning || _scanLocked || widget.presenter.busy) return;
    setState(() => _scanLocked = true);
    Map<String, Object?> payload = {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) payload = decoded;
    } on FormatException {
      // The presenter reports invalid codes without exposing scanned content.
    }
    final presenter = widget.presenter;
    await presenter.redeemQr(payload);
    if (!mounted || presenter != widget.presenter || !_scanning) return;
    if (presenter.destination == PairingDestination.manual) {
      setState(() => _invalidScan = true);
    } else {
      setState(() => _scanning = false);
    }
  }

  void _manual() {
    setState(() {
      _scanning = false;
      _scanLocked = false;
      _invalidScan = false;
    });
  }

  @override
  void initState() {
    super.initState();
    widget.presenter.start();
  }

  @override
  void didUpdateWidget(ApprovedPairingFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presenter != widget.presenter) {
      _scanning = false;
      _scanLocked = false;
      _invalidScan = false;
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
        PairingDestination.eligibility => PairingEligibilityScreen(
          phase: presenter.eligibilityChecking
              ? PairingPhase.checking
              : PairingPhase.failed,
          onRetry: presenter.loadEligibility,
        ),
        PairingDestination.sources => SourceListScreen(
          current: presenter.state.capacity!.current,
          maximum: presenter.state.capacity!.maximum,
          phase:
              presenter.canAddSource || !presenter.state.capacity!.isAvailable
              ? PairingPhase.active
              : PairingPhase.unavailable,
          sourceNames: presenter.sourceNames,
          onAdd: presenter.showIntroduction,
          onManage: widget.onManageDevices,
        ),
        PairingDestination.introduction => PairingIntroductionScreen(
          onContinue: presenter.create,
        ),
        PairingDestination.manual when _scanning => SourceScannerScreen(
          phase: PairingPhase.active,
          busy: presenter.busy,
          invalid: _invalidScan,
          onScan: () => setState(() {
            _scanLocked = false;
            _invalidScan = false;
          }),
          onManual: _manual,
          onBack: _manual,
          camera: presenter.busy
              ? const SizedBox.shrink()
              : widget.scannerBuilder?.call(context, _detected) ??
                    _PairingQrCamera(onDetected: _detected),
        ),
        PairingDestination.manual => ManualCodeScreen(
          phase: presenter.busy
              ? PairingPhase.submitting
              : presenter.invalidCode
              ? PairingPhase.invalid
              : PairingPhase.active,
          onSubmit: presenter.redeemManual,
          onBack: cancel,
          onScan: () => setState(() => _scanning = true),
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
          onRetry: presenter.canRetryCurrent
              ? presenter.retry
              : presenter.isMain
              ? presenter.create
              : widget.onExit,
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
          if (!didPop) {
            if (_scanning && !presenter.busy) {
              _manual();
            } else {
              cancel();
            }
          }
        },
        child: screen,
      );
    },
  );
}

class _PairingQrCamera extends StatefulWidget {
  const _PairingQrCamera({required this.onDetected});
  final ValueChanged<String> onDetected;

  @override
  State<_PairingQrCamera> createState() => _PairingQrCameraState();
}

class _PairingQrCameraState extends State<_PairingQrCamera> {
  final _controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MobileScanner(
    controller: _controller,
    onDetect: (capture) {
      for (final barcode in capture.barcodes) {
        if (barcode.format == BarcodeFormat.qrCode &&
            barcode.rawValue != null) {
          widget.onDetected(barcode.rawValue!);
          break;
        }
      }
    },
    errorBuilder: (context, error) => Center(
      child: PairingMessage(
        warning: true,
        text: error.errorCode == MobileScannerErrorCode.permissionDenied
            ? approvedText(
                context,
                'Kameraya izin verilmedi. Kodu elle girebilirsin.',
                'Camera permission was not granted. You can enter the code manually.',
              )
            : approvedText(
                context,
                'Tarayıcı bu cihazda kullanılamıyor.',
                'The scanner is unavailable on this device.',
              ),
      ),
    ),
  );
}
