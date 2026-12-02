/// The current, explicitly granted foreground relay lease.
abstract interface class NotificationConsentLease {
  int get generation;

  Future<bool> consentCurrent({
    required String packageName,
    required String userId,
    required String deviceId,
    required String peerId,
    int? leaseGeneration,
  });

  void stop();
}
