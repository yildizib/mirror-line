/// Result of a confirmed local sign-out, without exposing credentials.
enum SignOutOutcome {
  signedOut,
  remoteUnconfirmed,
  localClearFailed,
  superseded,
}

class AccountCredentials {
  const AccountCredentials({required this.email, required this.password});

  final String email;
  final String password;
}

class AccountTokenSet {
  const AccountTokenSet({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.deviceId,
  });

  final String accessToken;
  final String refreshToken;
  final String userId;
  final String deviceId;
}

class AccountRegistration {
  const AccountRegistration(this.userId);

  final String userId;
}

class EmailVerificationStatus {
  const EmailVerificationStatus({
    required this.verified,
    required this.expired,
    required this.retryAfterSeconds,
  });

  final bool verified;
  final bool expired;
  final int retryAfterSeconds;
}

class EmailVerificationResend {
  const EmailVerificationResend({
    required this.sent,
    required this.retryAfterSeconds,
  });

  final bool sent;
  final int retryAfterSeconds;
}

class DeviceEnrollmentChallenge {
  const DeviceEnrollmentChallenge({
    required this.enrollmentToken,
    required this.challenge,
  });

  final String enrollmentToken;
  final String challenge;
}

sealed class LoginOutcome {
  const LoginOutcome();
}

class AuthenticatedLogin extends LoginOutcome {
  const AuthenticatedLogin(this.tokens);

  final AccountTokenSet tokens;
}

class EnrollmentRequiredLogin extends LoginOutcome {
  const EnrollmentRequiredLogin(this.challenge);

  final DeviceEnrollmentChallenge challenge;
}

class DeviceEnrollmentRequest {
  const DeviceEnrollmentRequest({
    required this.enrollmentToken,
    required this.role,
    required this.platform,
    required this.appVersion,
    required this.displayName,
    required this.signingPublicKey,
    required this.encryptionPublicKey,
    required this.proofSignature,
  });

  final String enrollmentToken;
  final String role;
  final String platform;
  final String appVersion;
  final String displayName;
  final String signingPublicKey;
  final String encryptionPublicKey;
  final String proofSignature;
}

class AccountSession {
  const AccountSession({
    required this.sessionId,
    required this.deviceId,
    required this.issuedAt,
    required this.expiresAt,
    required this.status,
    this.lastUsedAt,
    this.endedAt,
    this.endReason,
    this.current = false,
  });

  final String sessionId;
  final String deviceId;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final DateTime? lastUsedAt;
  final String status;
  final DateTime? endedAt;
  final String? endReason;
  final bool current;
}

class AccountPage<T> {
  const AccountPage({required this.items, this.nextCursor});

  final List<T> items;
  final String? nextCursor;
}

class AccountLastLogin {
  const AccountLastLogin({this.occurredAt, this.deviceId});

  final DateTime? occurredAt;
  final String? deviceId;
}

/// Deliberately contains only the server's safe, allowlisted audit fields.
class AccountAuditEvent {
  const AccountAuditEvent({
    required this.id,
    required this.eventType,
    required this.result,
    required this.occurredAt,
    this.deviceId,
    this.sessionId,
    this.pairingSessionId,
    this.correlationId,
    this.reasonCode,
  });

  final int id;
  final String eventType;
  final String result;
  final String? deviceId;
  final String? sessionId;
  final String? pairingSessionId;
  final String? correlationId;
  final String? reasonCode;
  final DateTime occurredAt;
}

class AccountDevice {
  const AccountDevice({
    required this.deviceId,
    required this.role,
    required this.status,
    required this.displayName,
    required this.createdAt,
  });

  final String deviceId;
  final String role;
  final String status;
  final String displayName;
  final DateTime createdAt;
}

enum RegisteredDeviceRole { main, source, unknown }

enum RegisteredDeviceStatus { active, pending, retired, revoked, unknown }

/// Presentation-only device information; it deliberately contains no ID.
class RegisteredDeviceView {
  const RegisteredDeviceView({
    required this.displayName,
    required this.role,
    required this.status,
    required this.createdAt,
    required this.isCurrentDevice,
  });

  final String? displayName;
  final RegisteredDeviceRole role;
  final RegisteredDeviceStatus status;
  final DateTime createdAt;
  final bool isCurrentDevice;
}
