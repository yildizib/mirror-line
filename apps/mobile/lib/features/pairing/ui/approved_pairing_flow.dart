import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/pairing/ui_service/pairing_flow_presenter.dart';
import 'package:mirrorline/features/pairing/ui_service/camera_permission_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

typedef PairingScannerBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onDetected);
typedef PairingScannerWithErrorBuilder =
    Widget Function(
      BuildContext context,
      ValueChanged<String> onDetected,
      ValueChanged<bool> onError,
    );

/// The composition root owns the presenter. Screens invoke only its UI-service
/// methods; no protocol identity or signed material becomes visible text.
class ApprovedPairingFlow extends ConsumerStatefulWidget {
  const ApprovedPairingFlow({
    required this.presenter,
    required this.onExit,
    required this.onCompleted,
    required this.onManageDevices,
    this.onRemoveConnection,
    this.sourceName,
    this.scannerBuilder,
    this.scannerWithErrorBuilder,
    super.key,
  });
  final PairingFlowPresenter presenter;
  final VoidCallback onExit;
  final VoidCallback onCompleted;
  final VoidCallback onManageDevices;
  final VoidCallback? onRemoveConnection;
  final String? sourceName;
  final PairingScannerBuilder? scannerBuilder;
  final PairingScannerWithErrorBuilder? scannerWithErrorBuilder;

  @override
  ConsumerState<ApprovedPairingFlow> createState() =>
      _ApprovedPairingFlowState();
}

class _ApprovedPairingFlowState extends ConsumerState<ApprovedPairingFlow>
    with WidgetsBindingObserver {
  bool _scanning = false;
  bool _showLimit = false;
  bool _showSecurity = false;
  bool _cameraError = false;
  bool _cameraUnavailable = false;
  int _cameraRevision = 0;
  int _scannerGeneration = 0;
  bool _scanLocked = false;
  bool _invalidScan = false;

  bool _scannerCurrent(int generation, PairingFlowPresenter presenter) =>
      mounted &&
      generation == _scannerGeneration &&
      identical(presenter, widget.presenter) &&
      _scanning &&
      presenter.destination == PairingDestination.manual;

  Future<void> _detected(
    String raw,
    int generation,
    PairingFlowPresenter presenter,
  ) async {
    if (!_scannerCurrent(generation, presenter) ||
        _scanLocked ||
        presenter.busy) {
      return;
    }
    setState(() {
      _scanLocked = true;
      _scannerGeneration++;
      _cameraRevision++;
    });
    final operationGeneration = _scannerGeneration;
    Map<String, Object?> payload = {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) payload = decoded;
    } on FormatException {
      // The presenter reports invalid codes without exposing scanned content.
    }
    await presenter.redeemQr(payload);
    if (!mounted ||
        operationGeneration != _scannerGeneration ||
        !identical(presenter, widget.presenter) ||
        !_scanning) {
      return;
    }
    if (presenter.destination == PairingDestination.invalidCode) {
      setState(() => _scanning = false);
    } else if (presenter.destination == PairingDestination.manual) {
      setState(() => _invalidScan = true);
    } else {
      setState(() => _scanning = false);
    }
  }

  void _manual() {
    setState(() {
      _scannerGeneration++;
      _scanning = false;
      _scanLocked = false;
      _invalidScan = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _scanning = !widget.presenter.isMain;
    WidgetsBinding.instance.addObserver(this);
    widget.presenter.start();
  }

  @override
  void didUpdateWidget(ApprovedPairingFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presenter != widget.presenter) {
      _scannerGeneration++;
      _scanning = !widget.presenter.isMain;
      _showLimit = false;
      _showSecurity = false;
      _cameraError = false;
      _cameraUnavailable = false;
      _scanLocked = false;
      _invalidScan = false;
      oldWidget.presenter.stop();
      widget.presenter.start();
    }
  }

  @override
  void dispose() {
    _scannerGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    widget.presenter.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || widget.presenter.isMain) return;
    unawaited(_refreshCamera());
  }

  Future<void> _refreshCamera() async {
    final generation = _scannerGeneration;
    final presenter = widget.presenter;
    final controller = ref.read(cameraPermissionControllerProvider);
    await controller.refresh();
    if (_scannerCurrent(generation, presenter) &&
        !_cameraUnavailable &&
        controller.state == CameraPermissionState.granted) {
      setState(() {
        _scannerGeneration++;
        _cameraError = false;
        _cameraRevision++;
      });
    }
  }

  void _cameraFailed(
    bool permissionDenied,
    int generation,
    PairingFlowPresenter presenter,
  ) {
    if (_cameraError || !_scannerCurrent(generation, presenter)) return;
    setState(() {
      _scannerGeneration++;
      _cameraError = true;
      _cameraUnavailable = !permissionDenied;
    });
    if (permissionDenied) {
      unawaited(ref.read(cameraPermissionControllerProvider).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = widget.presenter.isMain
        ? null
        : ref.watch(cameraPermissionControllerProvider);
    return ListenableBuilder(
      listenable: widget.presenter,
      builder: (context, _) {
        final presenter = widget.presenter;
        final scannerGeneration = _scannerGeneration;
        final role = presenter.isMain ? PairingRole.main : PairingRole.source;
        final name =
            widget.sourceName ??
            approvedText(context, 'Kaynak Telefon', 'Source Phone');
        Future<void> cancel() async {
          if (await presenter.cancel() && mounted) widget.onExit();
        }

        final progress = presenter.securityProgress;
        final securityPhase = switch (progress) {
          PairingSecurityProgress.waitingProof => PairingPhase.waitingProof,
          PairingSecurityProgress.comparisonRequired =>
            PairingPhase.comparisonRequired,
          PairingSecurityProgress.waitingPeer => PairingPhase.waitingPeer,
          PairingSecurityProgress.verified => PairingPhase.verified,
          PairingSecurityProgress.failed => PairingPhase.securityFailed,
          null => null,
        };
        void showSecurity() => setState(() => _showSecurity = true);
        final screen = _showSecurity && securityPhase != null
            ? PairingSecurityStatusScreen(
                phase: securityPhase,
                busy: presenter.busy,
                onContinue: () {},
                onCancel: cancel,
                onBack: () => setState(() => _showSecurity = false),
              )
            : switch (presenter.destination) {
                PairingDestination.eligibility => PairingEligibilityScreen(
                  phase: presenter.eligibilityChecking
                      ? PairingPhase.checking
                      : PairingPhase.failed,
                  onRetry: presenter.loadEligibility,
                ),
                PairingDestination.sources
                    when _showLimit && !presenter.state.capacity!.isAvailable =>
                  PairingLimitScreen(
                    onManage: () {
                      setState(() => _showLimit = false);
                      widget.onManageDevices();
                    },
                    onBack: () => setState(() => _showLimit = false),
                  ),
                PairingDestination.sources => SourceListScreen(
                  current: presenter.state.capacity!.current,
                  maximum: presenter.state.capacity!.maximum,
                  phase:
                      presenter.canAddSource ||
                          !presenter.state.capacity!.isAvailable
                      ? PairingPhase.active
                      : PairingPhase.unavailable,
                  sourceNames: presenter.sourceNames,
                  onAdd: presenter.showIntroduction,
                  onManage: widget.onManageDevices,
                  onLimit: () => setState(() => _showLimit = true),
                ),
                PairingDestination.invalidCode => InvalidPairingCodeScreen(
                  phase: switch (presenter.codeFailure) {
                    PairingCodeFailure.expired => PairingPhase.expired,
                    PairingCodeFailure.used => PairingPhase.codeUsed,
                    _ => PairingPhase.invalid,
                  },
                  onNewCode: () {
                    presenter.retryCode();
                    setState(() {
                      _scannerGeneration++;
                      _scanning = true;
                      _scanLocked = false;
                      _invalidScan = false;
                    });
                  },
                  onCancel: cancel,
                ),
                PairingDestination.introduction => PairingIntroductionScreen(
                  onContinue: presenter.create,
                ),
                PairingDestination.manual when _scanning => SourceScannerScreen(
                  phase: !_cameraError
                      ? PairingPhase.active
                      : (camera?.busy ?? false)
                      ? PairingPhase.checking
                      : _cameraUnavailable
                      ? PairingPhase.unavailable
                      : switch (camera!.state) {
                          CameraPermissionState.denied => PairingPhase.denied,
                          CameraPermissionState.permanentlyDenied =>
                            PairingPhase.permanentlyDenied,
                          _ => PairingPhase.unavailable,
                        },
                  busy: presenter.busy || (camera?.busy ?? false),
                  invalid: _invalidScan,
                  settingsFailed: camera?.settingsFailed ?? false,
                  onCameraRetry: () => setState(() {
                    _scannerGeneration++;
                    _cameraError = false;
                    _cameraUnavailable = false;
                    _cameraRevision++;
                  }),
                  onSettings: () => unawaited(camera!.openSettings()),
                  onScan: () => setState(() {
                    _scannerGeneration++;
                    _cameraRevision++;
                    _scanLocked = false;
                    _invalidScan = false;
                  }),
                  onManual: _manual,
                  onBack: _manual,
                  camera: presenter.busy
                      ? const SizedBox.shrink()
                      : widget.scannerWithErrorBuilder?.call(
                              context,
                              (raw) =>
                                  _detected(raw, scannerGeneration, presenter),
                              (denied) => _cameraFailed(
                                denied,
                                scannerGeneration,
                                presenter,
                              ),
                            ) ??
                            widget.scannerBuilder?.call(
                              context,
                              (raw) =>
                                  _detected(raw, scannerGeneration, presenter),
                            ) ??
                            _PairingQrCamera(
                              key: ValueKey(_cameraRevision),
                              onDetected: (raw) =>
                                  _detected(raw, scannerGeneration, presenter),
                              onError: (denied) => _cameraFailed(
                                denied,
                                scannerGeneration,
                                presenter,
                              ),
                            ),
                ),
                PairingDestination.manual => ManualCodeScreen(
                  phase: presenter.busy
                      ? PairingPhase.submitting
                      : switch (presenter.codeFailure) {
                          PairingCodeFailure.invalid => PairingPhase.invalid,
                          PairingCodeFailure.expired => PairingPhase.expired,
                          PairingCodeFailure.used => PairingPhase.codeUsed,
                          null => PairingPhase.active,
                        },
                  onSubmit: presenter.redeemManual,
                  onEdited: presenter.retryCode,
                  onBack: cancel,
                  onScan: () => setState(() {
                    _scannerGeneration++;
                    _cameraRevision++;
                    _scanning = true;
                  }),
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
                  busy: presenter.busy,
                  onSecurity: securityPhase == null ? null : showSecurity,
                ),
                PairingDestination.review => ReviewSourceScreen(
                  sourceName: name,
                  deviceLabel: name,
                  submitting: presenter.busy,
                  onConfirm: presenter.confirmReview,
                  onSecurity: securityPhase == null ? null : showSecurity,
                ),
                PairingDestination.completed => PairingSuccessScreen(
                  role: role,
                  sourceName: name,
                  onNext: widget.onCompleted,
                  onSecurity: securityPhase == null ? null : showSecurity,
                ),
                PairingDestination.capacityLimited => PairingLimitScreen(
                  onManage: widget.onManageDevices,
                ),
                PairingDestination.alreadyPaired => AlreadyPairedScreen(
                  phase: PairingPhase.connectionUnknown,
                  onRemove: widget.onRemoveConnection ?? widget.onManageDevices,
                ),
                PairingDestination.failed => PairingFailureScreen(
                  phase: switch (presenter.failureReason) {
                    PairingFailureReason.rejected => PairingPhase.rejected,
                    PairingFailureReason.timedOut => PairingPhase.timedOut,
                    PairingFailureReason.quotaChanged =>
                      PairingPhase.quotaChanged,
                    PairingFailureReason.generic => PairingPhase.genericFailure,
                  },
                  onRetry: presenter.canRetryCurrent
                      ? presenter.retry
                      : presenter.isMain
                      ? presenter.create
                      : cancel,
                  retryIsBack: !presenter.canRetryCurrent && !presenter.isMain,
                  onCancel: cancel,
                  onManage: widget.onManageDevices,
                  busy: presenter.busy,
                  onSecurity: securityPhase == null ? null : showSecurity,
                ),
                PairingDestination.waiting => PairingSecurityStatusScreen(
                  phase: securityPhase ?? PairingPhase.waitingProof,
                  busy: presenter.busy,
                  onContinue: () {},
                  onRetry: presenter.refresh,
                  onCancel: cancel,
                ),
              };
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              if (_showSecurity) {
                setState(() => _showSecurity = false);
              } else if (_showLimit) {
                setState(() => _showLimit = false);
              } else if (_scanning && !presenter.busy) {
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
}

class _PairingQrCamera extends StatefulWidget {
  const _PairingQrCamera({
    required this.onDetected,
    required this.onError,
    super.key,
  });
  final ValueChanged<String> onDetected;
  final ValueChanged<bool> onError;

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
    errorBuilder: (context, error) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onError(
            error.errorCode == MobileScannerErrorCode.permissionDenied,
          );
        }
      });
      return Center(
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
      );
    },
  );
}
