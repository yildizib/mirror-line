enum DeviceKeyStatus { pending, active, retiring, retired, revoked }

enum KeyRotationReason { scheduled, manual, emergency }

class KeyLifecycleException implements Exception {
  const KeyLifecycleException(this.code);
  final String code;
  @override
  String toString() => 'KeyLifecycleException($code)';
}

class DevicePublicKeyVersion {
  const DevicePublicKeyVersion({
    required this.keyVersion,
    required this.status,
    required this.signingPublicKey,
    required this.encryptionPublicKey,
    this.activatedAt,
    this.verificationEndsAt,
  });

  factory DevicePublicKeyVersion.fromJson(Map<String, Object?> json) =>
      DevicePublicKeyVersion(
        keyVersion: json['keyVersion']! as int,
        status: DeviceKeyStatus.values.byName(
          (json['status']! as String).toLowerCase(),
        ),
        signingPublicKey: json['signingPublicKey']! as String,
        encryptionPublicKey: json['encryptionPublicKey']! as String,
        activatedAt: _date(json['activatedAt']),
        verificationEndsAt: _date(json['verificationEndsAt']),
      );

  final int keyVersion;
  final DeviceKeyStatus status;
  final String signingPublicKey;
  final String encryptionPublicKey;
  final DateTime? activatedAt;
  final DateTime? verificationEndsAt;

  bool canVerifyAt(DateTime now) =>
      status == DeviceKeyStatus.active ||
      (status == DeviceKeyStatus.retiring &&
          verificationEndsAt != null &&
          now.toUtc().isBefore(verificationEndsAt!));

  Map<String, Object?> toJson() => {
    'keyVersion': keyVersion,
    'status': status.name.toUpperCase(),
    'signingPublicKey': signingPublicKey,
    'encryptionPublicKey': encryptionPublicKey,
    'activatedAt': activatedAt?.toUtc().toIso8601String(),
    'verificationEndsAt': verificationEndsAt?.toUtc().toIso8601String(),
  };

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.parse(value as String).toUtc();
}

class DeviceKeyLifecycleState {
  const DeviceKeyLifecycleState({
    required this.activeKeyVersion,
    required this.keys,
    required this.recoveryRequired,
    this.rotationDueAt,
    this.pendingRotationId,
  });
  final int activeKeyVersion;
  final List<DevicePublicKeyVersion> keys;
  final bool recoveryRequired;
  final DateTime? rotationDueAt;
  final String? pendingRotationId;

  bool rotationDue(DateTime now) =>
      pendingRotationId == null &&
      rotationDueAt != null &&
      !now.toUtc().isBefore(rotationDueAt!);
}
