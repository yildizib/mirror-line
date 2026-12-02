import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart'
    as service;

enum SourceConsentPurpose {
  callObservation,
  smsObservation,
  smsReply,
  callReject,
}

final sourcePurposeConsentControllerProvider =
    ChangeNotifierProvider<SourcePurposeConsentController>(
      (ref) => SourcePurposeConsentController(
        ref.read(service.sourcePurposeConsentServiceProvider),
      ),
    );

class SourcePurposeConsentController extends ChangeNotifier {
  SourcePurposeConsentController(this._service) {
    _subscription = _service.changes.listen((_) => notifyListeners());
  }
  final service.SourcePurposeConsentService _service;
  late final StreamSubscription<void> _subscription;
  service.SourcePurpose _purpose(SourceConsentPurpose purpose) =>
      switch (purpose) {
        SourceConsentPurpose.callObservation =>
          service.SourcePurpose.callObservation,
        SourceConsentPurpose.smsObservation =>
          service.SourcePurpose.smsObservation,
        SourceConsentPurpose.smsReply => service.SourcePurpose.smsReply,
        SourceConsentPurpose.callReject => service.SourcePurpose.callReject,
      };
  bool granted(SourceConsentPurpose purpose) =>
      _service.granted(_purpose(purpose));
  Future<bool> grant(SourceConsentPurpose purpose) =>
      _service.grant(_purpose(purpose));
  void withdraw(SourceConsentPurpose purpose) =>
      _service.withdraw(_purpose(purpose));
  Future<void> refresh() async {
    for (final purpose in service.SourcePurpose.values) {
      final generation = _service.leaseGeneration(purpose);
      if (generation != null) {
        await _service.current(purpose, leaseGeneration: generation);
      }
    }
  }

  void foreground(bool value) => _service.foreground(value);
  void sessionChanged() => _service.withdrawAll();
  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
