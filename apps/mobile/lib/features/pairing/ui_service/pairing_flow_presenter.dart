import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mirrorline/features/pairing/domain/server_pairing_models.dart';
import 'package:mirrorline/features/pairing/ui_service/server_pairing_controller.dart';

enum PairingDestination {
  eligibility,
  invalidCode,
  sources,
  introduction,
  manual,
  code,
  waiting,
  comparison,
  review,
  completed,
  failed,
  capacityLimited,
  alreadyPaired,
}

enum PairingCodeFailure { invalid, expired, used }

enum PairingSecurityProgress {
  waitingProof,
  comparisonRequired,
  waitingPeer,
  verified,
  failed,
}

enum PairingFailureReason { generic, rejected, timedOut, quotaChanged }

/// Presentation orchestration over the existing UI service. No keys, native
/// camera, transport, or facade construction belongs in the widget tree.
class PairingFlowPresenter extends ChangeNotifier {
  PairingFlowPresenter({
    required this._controller,
    required this.isMain,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _confirmed = _controller.hasRecoveredLocalConfirmation;
  }

  final ServerPairingController _controller;
  final DateTime Function() _clock;
  final bool isMain;
  Timer? _timer;
  bool _disposed = false;
  bool busy = false;
  bool _reviewing = false;
  bool _confirmed = false;
  bool _confirmationUncertain = false;
  int _ticks = 0;
  bool _checkingEligibility = false;
  bool _eligibilityFailed = false;
  bool _showIntroduction = false;
  bool _qrCodeFailure = false;
  ServerPairingUiState get state => _controller.state;
  bool get canRetryCurrent =>
      _confirmationUncertain ||
      (state.transaction != null &&
          !state.transaction!.state.isTerminal &&
          !expired);

  void start() {
    if (_timer != null || _disposed) return;
    if (isMain && state.transaction == null) {
      unawaited(loadEligibility());
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      notifyListeners();
      final transaction = state.transaction;
      if (++_ticks % 3 == 0 &&
          !busy &&
          transaction != null &&
          !transaction.state.isTerminal &&
          !expired) {
        unawaited(refresh());
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Duration get remaining {
    final expires = state.expiresAt;
    if (expires == null) return Duration.zero;
    final value = expires.difference(_clock());
    return value.isNegative ? Duration.zero : value;
  }

  bool get expired =>
      state.transaction?.state == ServerPairingState.expired ||
      state.failure?.code == ServerPairingFailureCode.codeExpired ||
      (state.expiresAt != null && remaining == Duration.zero);
  bool get expiring => !expired && remaining <= const Duration(minutes: 1);
  String get remainingLabel {
    final seconds = remaining.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  String? get transferCode => expired ? null : state.transaction?.code?.code;
  String? get qrPayload => expired || state.transaction?.code == null
      ? null
      : jsonEncode(state.transaction!.code!.toQrPayload());
  String? get comparison =>
      !expired && state.transaction?.needsComparison == true
      ? state.transaction?.comparison?.value
      : null;
  bool get rejected =>
      state.transaction?.state == ServerPairingState.rejected ||
      state.failure?.code == ServerPairingFailureCode.comparisonMismatch;
  PairingFailureReason get failureReason {
    if (state.failure?.code == ServerPairingFailureCode.deviceLimitReached) {
      return PairingFailureReason.quotaChanged;
    }
    if (rejected) return PairingFailureReason.rejected;
    if (expired) return PairingFailureReason.timedOut;
    return PairingFailureReason.generic;
  }

  /// Never treats the other phone's confirmation as local consent.
  PairingSecurityProgress? get securityProgress {
    final transaction = state.transaction;
    if (state.failure != null) return PairingSecurityProgress.failed;
    if (transaction == null) return null;
    if (transaction.state == ServerPairingState.completed) {
      return _confirmed
          ? PairingSecurityProgress.verified
          : PairingSecurityProgress.failed;
    }
    if (transaction.state.isTerminal || expired) {
      return PairingSecurityProgress.failed;
    }
    if (transaction.needsComparison) {
      return _confirmed
          ? PairingSecurityProgress.waitingPeer
          : PairingSecurityProgress.comparisonRequired;
    }
    return PairingSecurityProgress.waitingProof;
  }

  PairingCodeFailure? get codeFailure => switch (state.failure?.code) {
    ServerPairingFailureCode.codeInvalid => PairingCodeFailure.invalid,
    ServerPairingFailureCode.codeExpired => PairingCodeFailure.expired,
    ServerPairingFailureCode.codeUsed => PairingCodeFailure.used,
    _ => null,
  };

  bool get invalidCode => codeFailure != null;

  void retryCode() {
    if (busy || _disposed || codeFailure == null) return;
    _qrCodeFailure = false;
    _controller.clearCodeFailure();
    notifyListeners();
  }

  Future<void> loadEligibility() async {
    if (busy ||
        _disposed ||
        _checkingEligibility ||
        !isMain ||
        state.transaction != null) {
      return;
    }
    _checkingEligibility = true;
    _eligibilityFailed = false;
    _showIntroduction = false;
    notifyListeners();
    try {
      final eligibility = await _controller.loadEligibility();
      if (eligibility is! ServerPairingSuccess<PairingEligibility>) {
        _eligibilityFailed = true;
        return;
      }
      if (_disposed) return;
      final devices = await _controller.loadDevices();
      if (devices is! ServerPairingSuccess<List<PairingDeviceSummary>>) {
        _eligibilityFailed = true;
      }
    } finally {
      _checkingEligibility = false;
      if (!_disposed) notifyListeners();
    }
  }

  List<String> get sourceNames => state.devices
      .where(
        (device) =>
            device.role == ServerPairingRole.source &&
            device.status == ServerPairingDeviceStatus.active,
      )
      .map((device) => device.displayName)
      .toList();

  bool get canAddSource =>
      state.eligibility?.eligible == true &&
      state.capacity?.isAvailable == true &&
      !_eligibilityFailed;

  void showIntroduction() {
    if (!canAddSource || _checkingEligibility) return;
    _showIntroduction = true;
    notifyListeners();
  }

  PairingDestination get destination {
    if (isMain && state.transaction == null && !_showIntroduction) {
      if (_checkingEligibility ||
          _eligibilityFailed ||
          state.eligibility == null) {
        return PairingDestination.eligibility;
      }
      return PairingDestination.sources;
    }
    if (busy && !isMain && state.transaction == null) {
      return PairingDestination.manual;
    }
    if (state.phase == ServerPairingUiPhase.capacityLimited) {
      return state.transaction != null &&
              state.failure?.code == ServerPairingFailureCode.deviceLimitReached
          ? PairingDestination.failed
          : PairingDestination.capacityLimited;
    }
    if (state.phase == ServerPairingUiPhase.alreadyPaired) {
      return PairingDestination.alreadyPaired;
    }
    if (state.transaction?.state == ServerPairingState.completed) {
      return _confirmed
          ? PairingDestination.completed
          : PairingDestination.failed;
    }
    if (state.failure != null) {
      if (!isMain && invalidCode && _qrCodeFailure) {
        return PairingDestination.invalidCode;
      }
      return invalidCode && !isMain
          ? PairingDestination.manual
          : PairingDestination.failed;
    }
    if (state.transaction?.state.isTerminal == true || expired) {
      return isMain && state.transaction?.code != null
          ? PairingDestination.code
          : PairingDestination.failed;
    }
    if (_reviewing) return PairingDestination.review;
    if (comparison != null && !_confirmed) return PairingDestination.comparison;
    if (state.transaction?.code != null &&
        state.transaction?.state == ServerPairingState.created) {
      return PairingDestination.code;
    }
    if (state.transaction != null || busy) return PairingDestination.waiting;
    return isMain ? PairingDestination.introduction : PairingDestination.manual;
  }

  bool get eligibilityChecking => _checkingEligibility;

  Future<void> create() => _run(() async {
    if (isMain &&
        state.transaction == null &&
        (!_showIntroduction || !canAddSource)) {
      return;
    }
    if (_confirmationUncertain && !await _recoverUncertain()) return;
    final previous = state.transaction;
    if (previous != null && !previous.state.isTerminal && !expired) {
      final result = await _controller.cancel();
      if (result is ServerPairingFailureResult<ServerPairingTransaction>) {
        return;
      }
    }
    _reviewing = false;
    _confirmed = false;
    await _controller.createMain();
  });

  Future<void> redeemManual(String value) => _run(() async {
    _qrCodeFailure = false;
    if (_confirmationUncertain && !await _recoverUncertain()) return;
    _reviewing = false;
    _confirmed = false;
    await _controller.redeemCode(value);
    await _provideProofIfNeeded();
  });

  Future<void> redeemQr(Map<String, Object?> payload) => _run(() async {
    _qrCodeFailure = true;
    if (_confirmationUncertain && !await _recoverUncertain()) return;
    final PairingTransferPayload transfer;
    try {
      transfer = PairingTransferPayload.fromQrPayload(payload);
    } on FormatException {
      // Reuse the controller's safe invalid-code state, without forwarding
      // unvalidated QR fields or inventing a pairing identifier.
      await _controller.redeemCode('');
      return;
    }
    _reviewing = false;
    _confirmed = false;
    await _controller.redeem(transfer);
    await _provideProofIfNeeded();
  });

  Future<void> refresh() => _run(() async {
    if (_confirmationUncertain) {
      await _recoverUncertain();
      return;
    }
    await _controller.refresh();
    await _provideProofIfNeeded();
  });

  Future<void> _provideProofIfNeeded() async {
    if (state.failure == null && state.transaction?.canSubmitProof == true) {
      await _controller.submitProof();
    }
  }

  void match() {
    if (busy || comparison == null) return;
    if (isMain) {
      _reviewing = true;
      notifyListeners();
    } else {
      unawaited(confirmReview());
    }
  }

  Future<void> confirmReview() => _run(() async {
    if (comparison == null) return;
    final result = await _controller.confirmComparison(true);
    // Local confirmation is persisted before sending; a failed response must
    // not be mistaken for a new human trust decision.
    if (result is ServerPairingSuccess<ServerPairingTransaction>) {
      _confirmed = true;
      _reviewing = false;
      _confirmationUncertain = false;
    } else {
      _confirmationUncertain = true;
      _reviewing = false;
    }
  });

  /// Retry an ambiguous confirmation without requesting a second trust choice.
  Future<void> retry() => _run(() async {
    if (_confirmationUncertain) {
      await _recoverUncertain();
    } else if (state.transaction != null) {
      await _controller.refresh();
      await _provideProofIfNeeded();
    }
  });

  /// Returns true only if there was no locally persisted intent.
  Future<bool> _recoverUncertain() async {
    final result = await _controller.recoverConfirmation();
    if (result is ServerPairingSuccess<ServerPairingTransaction?>) {
      _confirmationUncertain = false;
      if (result.value != null) {
        _confirmed = true;
        return false;
      }
      return true;
    }
    return false;
  }

  Future<void> mismatch() => _run(() async {
    if (comparison == null) return;
    _reviewing = false;
    await _controller.confirmComparison(false);
  });

  Future<bool> cancel() async {
    if (busy) return false;
    var cancelled = false;
    await _run(() async {
      if (_confirmationUncertain && !await _recoverUncertain()) return;
      if (state.transaction == null || state.transaction!.state.isTerminal) {
        cancelled = true;
      } else {
        cancelled =
            await _controller.cancel()
                is ServerPairingSuccess<ServerPairingTransaction>;
      }
    });
    return cancelled;
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      await operation();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
