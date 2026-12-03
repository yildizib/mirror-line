import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';

void main() {
  test(
    'change registration email forwards credentials and maps outcomes',
    () async {
      final gateway = _FakeGateway();
      final controller = AccountController(
        AccountSessionFacade(gateway: gateway, tokenStore: _MemoryTokenStore()),
      );
      const credentials = AccountCredentials(
        email: 'old@example.com',
        password: 'secret',
      );
      final result = await controller.changeRegistrationEmail(
        credentials,
        ' New@Example.com ',
      );
      expect((result as AccountSuccess<String>).value, 'new@example.com');
      expect(gateway.changeEmailRequest, {
        'email': credentials.email,
        'password': credentials.password,
        'newEmail': ' New@Example.com ',
      });
      for (final entry in {
        'EMAIL_ALREADY_IN_USE': AccountFailureCode.emailAlreadyExists,
        'AUTH_INVALID_CREDENTIALS': AccountFailureCode.invalidCredentials,
        'AUTH_FORBIDDEN': AccountFailureCode.forbidden,
        'NETWORK_ERROR': AccountFailureCode.network,
      }.entries) {
        gateway.changeEmailError = AccountApiException(entry.key);
        final denied = await controller.changeRegistrationEmail(
          credentials,
          'new@example.com',
        );
        expect(
          (denied as AccountFailureResult<String>).failure.code,
          entry.value,
        );
        expect(controller.state.failure?.code, entry.value);
      }
      gateway.changeEmailError = null;
      gateway.changeEmailResponse = {'sent': false, 'retryAfterSeconds': 60};
      final malformed = await controller.changeRegistrationEmail(
        credentials,
        'new@example.com',
      );
      expect(
        (malformed as AccountFailureResult<String>).failure.code,
        AccountFailureCode.malformedResponse,
      );
      controller.dispose();
    },
  );

  test(
    'verification operations forward credentials and parse typed responses',
    () async {
      final gateway = _FakeGateway();
      final facade = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(),
      );
      const credentials = AccountCredentials(
        email: 'person@example.com',
        password: 'password',
      );
      final status =
          (await facade.verificationStatus(credentials)
                  as AccountSuccess<EmailVerificationStatus>)
              .value;
      expect(
        [status.verified, status.expired, status.retryAfterSeconds],
        [false, true, 12],
      );
      expect(gateway.verificationRequest, {
        'email': credentials.email,
        'password': credentials.password,
      });
      final resend =
          (await facade.resendVerification(credentials)
                  as AccountSuccess<EmailVerificationResend>)
              .value;
      expect([resend.sent, resend.retryAfterSeconds], [true, 60]);
      expect(gateway.resendRequest, gateway.verificationRequest);
    },
  );

  test(
    'verification rejects malformed responses and maps controller errors',
    () async {
      final gateway = _FakeGateway();
      final controller = AccountController(
        AccountSessionFacade(gateway: gateway, tokenStore: _MemoryTokenStore()),
      );
      const credentials = AccountCredentials(
        email: 'person@example.com',
        password: 'password',
      );
      for (final malformed in <Map<String, Object?>>[
        {'verified': 'false', 'expired': false, 'retryAfterSeconds': 1},
        {'verified': false, 'expired': false, 'retryAfterSeconds': -1},
        {'verified': false, 'expired': false},
      ]) {
        gateway.verificationResponse = malformed;
        final result = await controller.verificationStatus(credentials);
        expect(
          (result as AccountFailureResult<EmailVerificationStatus>)
              .failure
              .code,
          AccountFailureCode.malformedResponse,
        );
        expect(
          controller.state.failure?.code,
          AccountFailureCode.malformedResponse,
        );
        expect(controller.state.isWorking, isFalse);
      }
      gateway.resendResponse = {'sent': true, 'retryAfterSeconds': -1};
      final malformedResend = await controller.resendVerification(credentials);
      expect(
        (malformedResend as AccountFailureResult<EmailVerificationResend>)
            .failure
            .code,
        AccountFailureCode.malformedResponse,
      );
      gateway.verificationError = const AccountApiException(
        'AUTH_INVALID_CREDENTIALS',
      );
      final denied = await controller.verificationStatus(credentials);
      expect(
        (denied as AccountFailureResult<EmailVerificationStatus>).failure.code,
        AccountFailureCode.invalidCredentials,
      );
      expect(
        controller.state.failure?.code,
        AccountFailureCode.invalidCredentials,
      );
      gateway.verificationError = null;
      gateway.verificationResponse = {
        'verified': true,
        'expired': false,
        'retryAfterSeconds': 0,
      };
      await controller.verificationStatus(credentials);
      expect(controller.state.failure, isNull);
      controller.dispose();
    },
  );

  test(
    'registered devices project safe names and allowlisted values',
    () async {
      Map<String, Object?> device(
        String id,
        String name,
        String role,
        String status,
      ) => {
        'deviceId': id,
        'displayName': name,
        'role': role,
        'status': status,
        'createdAt': '2026-01-01T00:00:00Z',
      };
      final gateway = _FakeGateway()
        ..devicesResponse = [
          device('server-device', '  My phone  ', 'MAIN', 'ACTIVE'),
          device('other-device', 'Tablet other-device', 'SOURCE', 'PENDING'),
          device(
            'third',
            'Phone 11111111-1111-4111-8111-111111111111',
            'future',
            'RETIRED',
          ),
          device('fourth', 'unsafe\u202ename', 'MAIN', 'REVOKED'),
          device('fifth', '   ', 'SOURCE', 'unknown'),
        ];
      final facade = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      );
      final result = await facade.registeredDevices();
      final views =
          (result as AccountSuccess<List<RegisteredDeviceView>>).value;
      expect(views.first.displayName, 'My phone');
      expect(views.first.role, RegisteredDeviceRole.main);
      expect(views.first.status, RegisteredDeviceStatus.active);
      expect(views.first.isCurrentDevice, isTrue);
      expect(views[1].displayName, isNull);
      expect(views[1].role, RegisteredDeviceRole.source);
      expect(views[1].status, RegisteredDeviceStatus.pending);
      expect(views[2].displayName, isNull);
      expect(views[2].role, RegisteredDeviceRole.unknown);
      expect(views[2].status, RegisteredDeviceStatus.retired);
      expect(views[3].displayName, isNull);
      expect(views[3].status, RegisteredDeviceStatus.revoked);
      expect(views[4].displayName, isNull);
      expect(views[4].status, RegisteredDeviceStatus.unknown);
      expect(views.skip(1).every((view) => !view.isCurrentDevice), isTrue);
    },
  );

  test(
    'registered devices fail closed without auth or on gateway failure',
    () async {
      final gateway = _FakeGateway();
      final noAuth = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(),
      );
      expect(
        await noAuth.registeredDevices(),
        isA<AccountFailureResult<List<RegisteredDeviceView>>>(),
      );
      gateway.devicesError = const AccountApiException('NETWORK_ERROR');
      final controller = AccountController(
        AccountSessionFacade(
          gateway: gateway,
          tokenStore: _MemoryTokenStore(_tokens()),
        ),
      );
      expect(await controller.registeredDevices(), isNull);
      controller.dispose();
    },
  );
  test('register returns only the server-generated user identifier', () async {
    final gateway = _FakeGateway()
      ..registerResponse = {'userId': 'server-user'};
    final facade = AccountSessionFacade(
      gateway: gateway,
      tokenStore: _MemoryTokenStore(),
    );

    final result = await facade.register(
      const AccountCredentials(
        email: 'person@example.com',
        password: 'safe-password-123',
      ),
    );

    expect(result, isA<AccountSuccess<AccountRegistration>>());
    expect(
      (result as AccountSuccess<AccountRegistration>).value.userId,
      'server-user',
    );
  });

  test('registered devices reject duplicate device identifiers', () async {
    final gateway = _FakeGateway()
      ..devicesResponse = List.generate(
        2,
        (_) => {
          'deviceId': 'server-device',
          'displayName': 'Phone',
          'role': 'MAIN',
          'status': 'ACTIVE',
          'createdAt': '2026-01-01T00:00:00Z',
        },
      );
    final result = await AccountSessionFacade(
      gateway: gateway,
      tokenStore: _MemoryTokenStore(_tokens()),
    ).registeredDevices();
    expect(
      (result as AccountFailureResult<List<RegisteredDeviceView>>).failure.code,
      AccountFailureCode.malformedResponse,
    );
  });

  test('maps server errors to neutral typed failures', () async {
    final gateway = _FakeGateway()
      ..loginError = const AccountApiException('AUTH_INVALID_CREDENTIALS');
    final facade = AccountSessionFacade(
      gateway: gateway,
      tokenStore: _MemoryTokenStore(),
    );

    final result = await facade.login(
      const AccountCredentials(
        email: 'person@example.com',
        password: 'wrong-password',
      ),
    );

    expect(result, isA<AccountFailureResult<LoginOutcome>>());
    expect(
      (result as AccountFailureResult<LoginOutcome>).failure.code,
      AccountFailureCode.invalidCredentials,
    );
  });

  test(
    'maps forbidden by operation without disclosing server detail',
    () async {
      final loginGateway = _FakeGateway()
        ..loginError = const AccountApiException('AUTH_FORBIDDEN');
      final deviceGateway = _FakeGateway()
        ..sessionsError = const AccountApiException('AUTH_FORBIDDEN');

      final login =
          await AccountSessionFacade(
            gateway: loginGateway,
            tokenStore: _MemoryTokenStore(),
          ).login(
            const AccountCredentials(
              email: 'person@example.com',
              password: 'password-123456',
            ),
          );
      final sessions = await AccountSessionFacade(
        gateway: deviceGateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      ).listSessions();

      expect(
        (login as AccountFailureResult<LoginOutcome>).failure.code,
        AccountFailureCode.emailVerificationRequired,
      );
      expect(
        (sessions as AccountFailureResult<List<AccountSession>>).failure.code,
        AccountFailureCode.forbidden,
      );
    },
  );

  test('refresh rotation replaces both stored tokens', () async {
    final store = _MemoryTokenStore(
      const AccountTokenSet(
        accessToken: 'old-access',
        refreshToken: 'old-refresh',
        userId: 'server-user',
        deviceId: 'server-device',
      ),
    );
    final gateway = _FakeGateway()
      ..refreshResponse = {
        'accessToken': 'new-access',
        'refreshToken': 'new-refresh',
        'userId': 'server-user',
        'deviceId': 'server-device',
      };
    final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);

    final result = await facade.refresh();

    expect(result, isA<AccountSuccess<AccountTokenSet>>());
    expect(store.value?.accessToken, 'new-access');
    expect(store.value?.refreshToken, 'new-refresh');
    expect(store.value?.deviceId, 'server-device');
  });

  test('expired refresh clears stale local tokens', () async {
    final store = _MemoryTokenStore(_tokens());
    final gateway = _FakeGateway()
      ..refreshError = const AccountApiException('AUTH_SESSION_EXPIRED');
    final result = await AccountSessionFacade(
      gateway: gateway,
      tokenStore: store,
    ).refresh();

    expect(result, isA<AccountFailureResult<AccountTokenSet>>());
    expect(store.value, isNull);
  });

  test(
    'refresh rejects an identity mismatch without replacing tokens',
    () async {
      final store = _MemoryTokenStore(_tokens());
      final gateway = _FakeGateway()
        ..refreshResponse = {
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
          'userId': 'different-user',
          'deviceId': 'server-device',
        };
      final result = await AccountSessionFacade(
        gateway: gateway,
        tokenStore: store,
      ).refresh();

      expect(result, isA<AccountFailureResult<AccountTokenSet>>());
      expect(store.value, isNull);
    },
  );

  test('secure token storage writes one versioned rotation record', () async {
    final storage = _MemorySecureStore();
    final store = SecureAccountTokenStore(storage: storage);

    await store.write(_tokens());
    final restored = await store.read();

    expect(storage.writeCount, 1);
    expect(storage.values.keys, {'account_session_record_v1'});
    expect(restored?.userId, 'server-user');
    expect(restored?.deviceId, 'server-device');
    expect(storage.values.values.single, isNot(contains('password')));
  });

  test(
    'committed signal follows successful login and completed enrollment only',
    () async {
      final gateway = _FakeGateway();
      final store = _MemoryTokenStore();
      final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);
      addTearDown(facade.dispose);
      var events = 0;
      final fences = <Future<AuthenticatedSessionFence?>>[];
      final sub = facade.authenticatedSessionCommitted.listen((_) {
        events++;
        fences.add(
          facade.captureAuthenticatedSession(
            userId: 'server-user',
            deviceId: 'server-device',
          ),
        );
      });
      addTearDown(sub.cancel);
      const credentials = AccountCredentials(
        email: 'person@example.com',
        password: 'password',
      );
      gateway.loginError = const AccountApiException(
        'AUTH_INVALID_CREDENTIALS',
      );
      await facade.login(credentials);
      expect(events, 0);
      gateway.loginError = null;
      gateway.loginCompleter = Completer<Map<String, Object?>>();
      final pending = facade.login(credentials);
      expect(events, 0);
      gateway.loginCompleter!.complete({
        'enrollment': {
          'enrollmentToken': 'enrollment-token',
          'enrollmentChallenge': 'challenge',
        },
      });
      expect(await pending, isA<AccountSuccess<LoginOutcome>>());
      expect(events, 0);
      final enrollment = await facade.enroll(
        const DeviceEnrollmentRequest(
          enrollmentToken: 'enrollment-token',
          role: 'MAIN',
          platform: 'android',
          appVersion: '1',
          displayName: 'Phone',
          signingPublicKey: 's',
          encryptionPublicKey: 'e',
          proofSignature: 'p',
        ),
      );
      expect(events, 0);
      final lease = await facade.leaseFor(
        (enrollment as AccountSuccess<AccountTokenSet>).value,
      );
      final duplicateLease = await facade.leaseFor(store.value!);
      await Future.wait([
        facade.completeEnrollment(lease!),
        facade.completeEnrollment(duplicateLease!),
      ]);
      expect(events, 1);
      expect(await fences.single, isNotNull);
      await facade.completeEnrollment(duplicateLease);
      expect(events, 1);
      await facade.logout();
      expect(events, 1);
      gateway.loginCompleter = null;
      await facade.login(credentials);
      expect(events, 2);
      expect(await fences.last, isNotNull);
    },
  );

  test('association write failure emits no committed session', () async {
    final store = _MemoryTokenStore();
    final facade = AccountSessionFacade(
      gateway: _FakeGateway(),
      tokenStore: store,
      associationStore: _FailingAssociation(),
    );
    addTearDown(facade.dispose);
    var events = 0;
    final sub = facade.authenticatedSessionCommitted.listen((_) => events++);
    addTearDown(sub.cancel);
    final result = await facade.login(
      const AccountCredentials(email: 'person@example.com', password: 'secret'),
      deviceId: 'server-device',
    );
    expect(result, isA<AccountFailureResult<LoginOutcome>>());
    expect(store.value?.deviceId, 'server-device');
    expect(events, 0);
  });

  test(
    'delayed login after logout and same-token restoration emits no stale signal',
    () async {
      final response = Completer<Map<String, Object?>>();
      final started = Completer<void>();
      final store = _MemoryTokenStore(_tokens());
      final gateway = _FakeGateway()
        ..loginCompleter = response
        ..loginStarted = started;
      final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);
      addTearDown(facade.dispose);
      var events = 0;
      final sub = facade.authenticatedSessionCommitted.listen((_) => events++);
      addTearDown(sub.cancel);
      final pending = facade.login(
        const AccountCredentials(
          email: 'person@example.com',
          password: 'secret',
        ),
      );
      await started.future;
      await facade.logout();
      await store.write(_tokens());
      response.complete({
        'tokens': {
          'accessToken': 'access-token',
          'refreshToken': 'refresh-token',
          'userId': 'server-user',
          'deviceId': 'server-device',
        },
      });
      expect(await pending, isA<AccountFailureResult<LoginOutcome>>());
      expect(events, 0);
    },
  );

  test('enrollment stores server-issued device identifier', () async {
    final store = _MemoryTokenStore();
    final facade = AccountSessionFacade(
      gateway: _FakeGateway(),
      tokenStore: store,
    );

    final result = await facade.enroll(
      const DeviceEnrollmentRequest(
        enrollmentToken: 'enrollment-token',
        role: 'MAIN',
        platform: 'android',
        appVersion: '1.0.0',
        displayName: 'Primary',
        signingPublicKey: 'signing-key',
        encryptionPublicKey: 'encryption-key',
        proofSignature: 'proof',
      ),
    );

    expect(result, isA<AccountSuccess<AccountTokenSet>>());
    expect(store.value?.deviceId, 'server-device');
  });

  test('malformed server payload is a typed failure', () async {
    final gateway = _FakeGateway()..registerResponse = const {};
    final result =
        await AccountSessionFacade(
          gateway: gateway,
          tokenStore: _MemoryTokenStore(),
        ).register(
          const AccountCredentials(
            email: 'person@example.com',
            password: 'password-123456',
          ),
        );

    expect(result, isA<AccountFailureResult<AccountRegistration>>());
    expect(
      (result as AccountFailureResult<AccountRegistration>).failure.code,
      AccountFailureCode.malformedResponse,
    );
  });

  test(
    'logout clears local tokens even when server session is unavailable',
    () async {
      final store = _MemoryTokenStore(_tokens());
      final gateway = _FakeGateway()
        ..logoutError = const AccountApiException('AUTH_SESSION_EXPIRED');
      final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);

      final result = await facade.logout();

      expect(result, isA<AccountFailureResult<void>>());
      expect(store.value, isNull);
    },
  );

  test('expired session revocation clears stale local tokens', () async {
    final store = _MemoryTokenStore(_tokens());
    final gateway = _FakeGateway()
      ..revokeSessionError = const AccountApiException(
        'AUTH_SESSION_EXPIRED',
        statusCode: 401,
      );
    final result = await AccountSessionFacade(
      gateway: gateway,
      tokenStore: store,
    ).revokeSession('session-1');

    expect(result, isA<AccountFailureResult<void>>());
    expect(store.value, isNull);
  });

  test(
    'missing target session preserves the caller login and access',
    () async {
      final tokens = _tokens();
      final store = _MemoryTokenStore(tokens);
      final gateway = _FakeGateway()
        ..revokeSessionError = const AccountApiException(
          'AUTH_SESSION_EXPIRED',
          statusCode: 404,
        );
      final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);

      final result = await facade.revokeSession('missing-or-foreign-session');

      expect(
        (result as AccountFailureResult<void>).failure.code,
        AccountFailureCode.sessionNotFound,
      );
      expect(store.value, same(tokens));
      expect(
        await facade.listSessions(),
        isA<AccountSuccess<List<AccountSession>>>(),
      );
    },
  );

  test(
    'stale device and FCM operations clear local tokens centrally',
    () async {
      final deviceStore = _MemoryTokenStore(_tokens());
      final fcmStore = _MemoryTokenStore(_tokens());
      final deviceResult = await AccountSessionFacade(
        gateway: _FakeGateway()
          ..devicesError = const AccountApiException('DEVICE_REVOKED'),
        tokenStore: deviceStore,
      ).listDevices();
      final fcmResult = await AccountSessionFacade(
        gateway: _FakeGateway()
          ..fcmError = const AccountApiException('AUTH_SESSION_EXPIRED'),
        tokenStore: fcmStore,
      ).updateOwnFcmToken('fcm-address');

      expect(deviceResult, isA<AccountFailureResult<List<AccountDevice>>>());
      expect(fcmResult, isA<AccountFailureResult<void>>());
      expect(
        (fcmResult as AccountFailureResult<void>).failure.code,
        AccountFailureCode.sessionExpired,
      );
      expect(deviceStore.value, isNull);
      expect(fcmStore.value, isNull);
    },
  );

  test('FCM update without a session never reaches the gateway', () async {
    final gateway = _FakeGateway();
    final result = await AccountSessionFacade(
      gateway: gateway,
      tokenStore: _MemoryTokenStore(),
    ).updateOwnFcmToken('synthetic-registration-token');

    expect(
      (result as AccountFailureResult<void>).failure.code,
      AccountFailureCode.sessionExpired,
    );
    expect(gateway.fcmCalls, 0);
  });

  test('FCM gateway error does not expose its token in UI failure', () async {
    const token = 'synthetic-registration-token';
    final gateway = _FakeGateway()
      ..fcmError = const AccountApiException('gateway rejected $token');
    final controller = AccountController(
      AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      ),
    );
    addTearDown(controller.dispose);

    final result = await controller.updateOwnFcmToken(token);

    expect(gateway.fcmCalls, 1);
    expect(
      (result as AccountFailureResult<void>).failure.code,
      AccountFailureCode.unavailable,
    );
    expect(controller.state.failure?.code, AccountFailureCode.unavailable);
    expect(controller.state.failure.toString(), isNot(contains(token)));
    expect(controller.state.failure!.code.toString(), isNot(contains(token)));
  });

  test('expired FCM update does not clear a newer login', () async {
    final started = Completer<void>();
    final response = Completer<void>();
    final gateway = _FakeGateway()
      ..fcmStarted = started
      ..fcmCompleter = response;
    final store = _MemoryTokenStore(
      const AccountTokenSet(
        accessToken: 'old-access',
        refreshToken: 'old-refresh',
        userId: 'old-user',
        deviceId: 'old-device',
      ),
    );
    final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);

    final pending = facade.updateOwnFcmToken('synthetic-registration-token');
    await started.future;
    final login = await facade.login(
      const AccountCredentials(email: 'new@example.com', password: 'password'),
    );
    expect(login, isA<AccountSuccess<LoginOutcome>>());
    final newSession = store.value;
    expect(newSession?.accessToken, 'access-token');

    response.completeError(const AccountApiException('AUTH_SESSION_EXPIRED'));
    final result = await pending;

    expect(
      (result as AccountFailureResult<void>).failure.code,
      AccountFailureCode.sessionExpired,
    );
    expect(gateway.updatedFcmDeviceId, 'old-device');
    expect(store.value, same(newSession));
  });

  test('forgot and reset password remain neutral facade operations', () async {
    final gateway = _FakeGateway();
    final facade = AccountSessionFacade(
      gateway: gateway,
      tokenStore: _MemoryTokenStore(),
    );

    final forgot = await facade.requestPasswordReset('person@example.com');
    final reset = await facade.resetPassword(
      token: 'mail-token',
      password: 'new-password-123',
    );

    expect(forgot, isA<AccountSuccess<void>>());
    expect(reset, isA<AccountSuccess<void>>());
    expect(gateway.passwordResetEmail, 'person@example.com');
    expect(gateway.resetToken, 'mail-token');
  });

  test(
    'lists sessions and devices, updates FCM, and revokes devices safely',
    () async {
      final gateway = _FakeGateway()
        ..sessionsResponse = [
          {
            'sessionId': 'session-1',
            'deviceId': 'server-device',
            'issuedAt': '2026-11-24T00:00:00Z',
            'lastUsedAt': '2026-11-24T01:00:00Z',
            'expiresAt': '2026-12-24T00:00:00Z',
            'status': 'ACTIVE',
          },
        ]
        ..devicesResponse = [
          {
            'deviceId': 'server-device',
            'role': 'MAIN',
            'status': 'ACTIVE',
            'displayName': 'Primary',
            'createdAt': '2026-11-24T00:00:00Z',
          },
        ];
      final store = _MemoryTokenStore(_tokens());
      final facade = AccountSessionFacade(gateway: gateway, tokenStore: store);

      final sessions = await facade.listSessions();
      final devices = await facade.listDevices();
      final fcm = await facade.updateOwnFcmToken('fcm-address');
      final otherRevoke = await facade.revokeDevice('other-device');
      expect(otherRevoke, isA<AccountSuccess<void>>());
      expect(gateway.revokedDeviceId, 'other-device');
      expect(store.value?.deviceId, 'server-device');

      final selfRevoke = await facade.revokeDevice('server-device');

      expect(
        (sessions as AccountSuccess<List<AccountSession>>).value,
        hasLength(1),
      );
      expect(
        (devices as AccountSuccess<List<AccountDevice>>).value.single.role,
        'MAIN',
      );
      expect(fcm, isA<AccountSuccess<void>>());
      expect(gateway.updatedFcmDeviceId, 'server-device');
      expect(selfRevoke, isA<AccountSuccess<void>>());
      expect(gateway.revokedDeviceId, 'server-device');
      expect(store.value, isNull);
    },
  );

  test('ui service has no base or platform implementation imports', () {
    final source = File(
      'lib/features/account/ui_service/account_controller.dart',
    ).readAsStringSync();

    expect(source, isNot(contains('/base/')));
    expect(source, isNot(contains('/core/')));
    expect(source, contains('/facade/'));
    expect(source, contains('/domain/'));
  });

  test('models do not expose raw token or password values in diagnostics', () {
    const tokens = AccountTokenSet(
      accessToken: 'access-secret',
      refreshToken: 'refresh-secret',
      userId: 'server-user',
      deviceId: 'server-device',
    );
    const credentials = AccountCredentials(
      email: 'person@example.com',
      password: 'password-secret',
    );

    expect(tokens.toString(), isNot(contains('access-secret')));
    expect(tokens.toString(), isNot(contains('refresh-secret')));
    expect(credentials.toString(), isNot(contains('password-secret')));
  });

  test('controller clears an old failure after a successful login', () async {
    final gateway = _FakeGateway()
      ..loginError = const AccountApiException('AUTH_INVALID_CREDENTIALS');
    final controller = AccountController(
      AccountSessionFacade(gateway: gateway, tokenStore: _MemoryTokenStore()),
    );

    await controller.login(
      const AccountCredentials(email: 'person@example.com', password: 'wrong'),
    );
    gateway.loginError = null;
    await controller.login(
      const AccountCredentials(
        email: 'person@example.com',
        password: 'correct',
      ),
    );

    expect(controller.state.failure, isNull);
    expect(controller.state.isWorking, isFalse);
  });

  test('controller exposes password reset flow without base imports', () async {
    final gateway = _FakeGateway();
    final controller = AccountController(
      AccountSessionFacade(gateway: gateway, tokenStore: _MemoryTokenStore()),
    );

    final result = await controller.requestPasswordReset('person@example.com');

    expect(result, isA<AccountSuccess<void>>());
    expect(gateway.passwordResetEmail, 'person@example.com');
    expect(controller.state.failure, isNull);
  });

  test(
    'security history maps terminal metadata, cursors, and last login',
    () async {
      final gateway = _FakeGateway()
        ..sessionsResponse = [
          {
            'sessionId': 'session-2',
            'deviceId': 'server-device',
            'issuedAt': '2026-11-24T02:00:00Z',
            'lastUsedAt': null,
            'expiresAt': '2026-12-24T00:00:00Z',
            'status': 'REVOKED',
            'endedAt': '2026-11-24T03:00:00Z',
            'endReason': 'USER_REVOKED',
          },
        ]
        ..lastLoginResponse = {
          'occurredAt': '2026-11-24T02:00:00Z',
          'deviceId': '11111111-1111-4111-8111-111111111111',
        }
        ..securityAuditResponse = [
          {
            'id': 42,
            'eventType': 'SESSION_REVOKED',
            'result': 'SUCCESS',
            'deviceId': 'server-device',
            'sessionId': 'session-2',
            'reasonCode': 'USER_REVOKED',
            'occurredAt': '2026-11-24T03:00:00Z',
            'rawIp': 'must-not-be-exposed',
            'token': 'must-not-be-exposed',
          },
        ];
      final facade = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      );

      final sessions = await facade.sessionHistory(limit: 1, activeOnly: true);
      final lastLogin = await facade.lastLogin();
      final audit = await facade.securityAudit(limit: 1);

      final session =
          (sessions as AccountSuccess<AccountPage<AccountSession>>).value;
      expect(session.nextCursor, 'session-2');
      expect(session.items.single.endReason, 'USER_REVOKED');
      expect(session.items.single.endedAt, isNotNull);
      expect(
        (lastLogin as AccountSuccess<AccountLastLogin>).value.deviceId,
        '11111111-1111-4111-8111-111111111111',
      );
      final event = (audit as AccountSuccess<AccountPage<AccountAuditEvent>>)
          .value
          .items
          .single;
      expect(event.id, 42);
      expect(event.reasonCode, 'USER_REVOKED');
      expect(event.toString(), isNot(contains('must-not-be-exposed')));
      expect(gateway.sessionLimit, 1);
      expect(gateway.sessionActiveOnly, isTrue);
      expect(gateway.auditLimit, 1);

      await facade.sessionHistory(limit: 1, before: session.nextCursor);
      await facade.securityAudit(limit: 1, before: event.id);
      expect(gateway.sessionBefore, 'session-2');
      expect(gateway.auditBefore, 42);
    },
  );

  test(
    'history malformed responses and auth invalidation are typed safely',
    () async {
      final malformed = await AccountSessionFacade(
        gateway: _FakeGateway()
          ..securityAuditResponse = [
            {
              'id': 'not-a-number',
              'eventType': 'LOGIN',
              'result': 'SUCCESS',
              'occurredAt': '2026-11-24T00:00:00Z',
            },
          ],
        tokenStore: _MemoryTokenStore(_tokens()),
      ).securityAudit();
      final tokens = _tokens();
      final store = _MemoryTokenStore(tokens);
      final neutral = await AccountSessionFacade(
        gateway: _FakeGateway()
          ..auditError = const AccountApiException(
            'AUTH_SESSION_EXPIRED',
            statusCode: 404,
          ),
        tokenStore: store,
      ).securityAudit();

      expect(
        (malformed as AccountFailureResult<AccountPage<AccountAuditEvent>>)
            .failure
            .code,
        AccountFailureCode.malformedResponse,
      );
      expect(
        (neutral as AccountFailureResult<AccountPage<AccountAuditEvent>>)
            .failure
            .code,
        AccountFailureCode.sessionNotFound,
      );
      expect(store.value, same(tokens));
    },
  );

  test(
    'audit projection accepts only known codes and canonical identifiers',
    () async {
      const reference = '11111111-1111-4111-8111-111111111111';
      final gateway = _FakeGateway();
      final facade = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      );
      for (final sensitive in [
        'Bearer synthetic-access-token',
        'synthetic-password',
        'synthetic-private-key',
        'ABCDEF2345',
        'synthetic-signature-proof',
        'synthetic-plaintext',
        'synthetic-ciphertext',
        '192.0.2.42',
        'SocketException: synthetic error',
        '/Users/example/private/path',
      ]) {
        gateway.securityAuditResponse = [
          {
            'id': 1,
            'eventType': sensitive,
            'result': sensitive,
            'deviceId': sensitive,
            'sessionId': sensitive,
            'pairingSessionId': sensitive,
            'correlationId': sensitive,
            'reasonCode': sensitive,
            'occurredAt': '2026-11-24T00:00:00Z',
            'rawDetail': sensitive,
          },
        ];
        final result = await facade.securityAudit();
        final event = (result as AccountSuccess<AccountPage<AccountAuditEvent>>)
            .value
            .items
            .single;
        expect(event.eventType, 'UNKNOWN');
        expect(event.result, 'UNKNOWN');
        expect(event.deviceId, isNull);
        expect(event.sessionId, isNull);
        expect(event.pairingSessionId, isNull);
        expect(event.correlationId, isNull);
        expect(event.reasonCode, isNull);
      }
      gateway.securityAuditResponse = [
        {
          'id': 2,
          'eventType': 'KEY_ROTATION_REJECTED',
          'result': 'FAILURE',
          'deviceId': reference,
          'sessionId': reference,
          'pairingSessionId': reference,
          'correlationId': reference,
          'reasonCode': 'KEY_CONTINUITY_INVALID',
          'occurredAt': '2026-11-24T00:00:00Z',
        },
      ];
      final result = await facade.securityAudit();
      final accepted =
          (result as AccountSuccess<AccountPage<AccountAuditEvent>>)
              .value
              .items
              .single;
      expect(accepted.eventType, 'KEY_ROTATION_REJECTED');
      expect(accepted.result, 'FAILURE');
      expect(accepted.correlationId, reference);
      expect(accepted.reasonCode, 'KEY_CONTINUITY_INVALID');
    },
  );

  test(
    'session projection preserves the authenticated current marker only',
    () async {
      final gateway = _FakeGateway()
        ..sessionDetailResponse = {
          ..._sessionJson('session-detail'),
          'current': true,
          'endReason': 'sensitive exception detail',
        };
      final facade = AccountSessionFacade(
        gateway: gateway,
        tokenStore: _MemoryTokenStore(_tokens()),
      );
      final result = await facade.sessionDetail('session-detail');
      final session = (result as AccountSuccess<AccountSession>).value;
      expect(session.current, isTrue);
      expect(session.endReason, isNull);
      gateway.sessionDetailResponse = {
        ..._sessionJson('session-detail'),
        'current': 'true',
        'status': 'secret',
      };
      final bad = await facade.sessionDetail('session-detail');
      expect(bad, isA<AccountFailureResult<AccountSession>>());
    },
  );

  test(
    'controller exposes presentation-ready security history state',
    () async {
      final controller = AccountController(
        AccountSessionFacade(
          gateway: _FakeGateway()
            ..lastLoginResponse = {
              'occurredAt': '2026-11-24T00:00:00Z',
              'deviceId': '11111111-1111-4111-8111-111111111111',
            }
            ..sessionDetailResponse = _sessionJson('session-detail')
            ..securityAuditResponse = [
              {
                'id': 7,
                'eventType': 'LOGIN',
                'result': 'SUCCESS',
                'occurredAt': '2026-11-24T00:00:00Z',
              },
            ],
          tokenStore: _MemoryTokenStore(_tokens()),
        ),
      );

      await controller.loadLastLogin();
      await controller.loadSecurityAudit();
      await controller.loadSessionDetail('session-detail');

      expect(
        controller.state.lastLogin?.deviceId,
        '11111111-1111-4111-8111-111111111111',
      );
      expect(controller.state.auditEvents.single.eventType, 'LOGIN');
      expect(controller.state.selectedSession?.sessionId, 'session-detail');
      expect(controller.state.failure, isNull);
    },
  );

  test(
    'controller does not refetch an exhausted page or mix filters',
    () async {
      final gateway = _FakeGateway()
        ..sessionsResponse = [_sessionJson('only-session')];
      final controller = AccountController(
        AccountSessionFacade(
          gateway: gateway,
          tokenStore: _MemoryTokenStore(_tokens()),
        ),
      );

      await controller.loadSessionHistory(activeOnly: true);
      await controller.loadSessionHistory(activeOnly: true, append: true);
      await controller.loadSessionHistory(activeOnly: false, append: true);

      expect(gateway.sessionCalls, 2);
      expect(controller.state.sessions, hasLength(1));
      expect(controller.state.sessionActiveOnly, isFalse);
    },
  );

  test(
    'stale history completion cannot restore a logged-out account',
    () async {
      final gateway = _FakeGateway()
        ..sessionsCompleter = Completer<List<Map<String, Object?>>>();
      final controller = AccountController(
        AccountSessionFacade(
          gateway: gateway,
          tokenStore: _MemoryTokenStore(_tokens()),
        ),
      );

      final pending = controller.loadSessionHistory();
      await controller.logout();
      gateway.sessionsCompleter!.complete([_sessionJson('stale-session')]);
      await pending;

      expect(controller.state.sessions, isEmpty);
      expect(controller.state.auditEvents, isEmpty);
      expect(controller.state.lastLogin, isNull);
    },
  );

  test('real auth invalidation clears controller security state', () async {
    final controller = AccountController(
      AccountSessionFacade(
        gateway: _FakeGateway()
          ..sessionsError = const AccountApiException('AUTH_SESSION_EXPIRED'),
        tokenStore: _MemoryTokenStore(_tokens()),
      ),
    );
    controller.state = AccountUiState(
      sessions: [
        AccountSession(
          sessionId: 'old',
          deviceId: 'device',
          issuedAt: DateTime(2026),
          expiresAt: DateTime(2027),
          status: 'ACTIVE',
        ),
      ],
      auditEvents: [
        AccountAuditEvent(
          id: 1,
          eventType: 'LOGIN',
          result: 'SUCCESS',
          occurredAt: DateTime(2026),
        ),
      ],
    );

    await controller.loadSessionHistory();

    expect(controller.state.sessions, isEmpty);
    expect(controller.state.auditEvents, isEmpty);
  });

  test('neutral session 404 keeps existing controller history', () async {
    final controller = AccountController(
      AccountSessionFacade(
        gateway: _FakeGateway()
          ..sessionsError = const AccountApiException(
            'AUTH_SESSION_EXPIRED',
            statusCode: 404,
          ),
        tokenStore: _MemoryTokenStore(_tokens()),
      ),
    );
    controller.state = AccountUiState(sessions: [_session('retained')]);

    await controller.loadSessionHistory();

    expect(controller.state.sessions.single.sessionId, 'retained');
    expect(controller.state.failure?.code, AccountFailureCode.sessionNotFound);
  });

  test(
    'newer same-account history request wins over stale completion',
    () async {
      final first = Completer<List<Map<String, Object?>>>();
      final second = Completer<List<Map<String, Object?>>>();
      final gateway = _FakeGateway()..sessionCompleters = [first, second];
      final controller = AccountController(
        AccountSessionFacade(
          gateway: gateway,
          tokenStore: _MemoryTokenStore(_tokens()),
        ),
      );

      final oldRequest = controller.loadSessionHistory(activeOnly: true);
      final newRequest = controller.loadSessionHistory(activeOnly: false);
      second.complete([_sessionJson('new')]);
      await newRequest;
      first.complete([_sessionJson('old')]);
      await oldRequest;

      expect(controller.state.sessions.single.sessionId, 'new');
      expect(controller.state.sessionActiveOnly, isFalse);
    },
  );

  test('facade does not write a late login after logout', () async {
    final login = Completer<Map<String, Object?>>();
    final store = _MemoryTokenStore();
    final facade = AccountSessionFacade(
      gateway: _FakeGateway()..loginCompleter = login,
      tokenStore: store,
    );

    final pending = facade.login(
      const AccountCredentials(email: 'person@example.com', password: 'secret'),
    );
    await facade.logout();
    login.complete({
      'tokens': {
        'accessToken': 'late-access',
        'refreshToken': 'late-refresh',
        'userId': 'server-user',
        'deviceId': 'server-device',
      },
    });
    final result = await pending;

    expect(result, isA<AccountFailureResult<LoginOutcome>>());
    expect(store.value, isNull);
  });
}

AccountTokenSet _tokens() => const AccountTokenSet(
  accessToken: 'access-token',
  refreshToken: 'refresh-token',
  userId: 'server-user',
  deviceId: 'server-device',
);

Map<String, Object?> _sessionJson(String id) => {
  'sessionId': id,
  'deviceId': 'server-device',
  'issuedAt': '2026-11-24T00:00:00Z',
  'expiresAt': '2026-12-24T00:00:00Z',
  'status': 'ACTIVE',
};

AccountSession _session(String id) => AccountSession(
  sessionId: id,
  deviceId: 'server-device',
  issuedAt: DateTime(2026),
  expiresAt: DateTime(2027),
  status: 'ACTIVE',
);

class _FailingAssociation implements AccountDeviceAssociationStore {
  @override
  Future<AccountDeviceAssociation?> read() async => null;
  @override
  Future<void> write(AccountDeviceAssociation association) async =>
      throw StateError('write failed');
  @override
  Future<void> clear() async {}
}

class _MemoryTokenStore implements AccountTokenStore {
  _MemoryTokenStore([this.value]);

  AccountTokenSet? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<AccountTokenSet?> read() async => value;

  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
}

class _MemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> values = {};
  int writeCount = 0;

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writeCount++;
    values[key] = value;
  }
}

class _FakeGateway implements AccountApiGateway {
  Map<String, Object?> changeEmailResponse = {
    'sent': true,
    'retryAfterSeconds': 60,
  };
  Map<String, Object?>? changeEmailRequest;
  AccountApiException? changeEmailError;

  @override
  Future<Map<String, Object?>> changeRegistrationEmail(
    Map<String, Object?> request,
  ) async {
    changeEmailRequest = request;
    if (changeEmailError != null) throw changeEmailError!;
    return changeEmailResponse;
  }

  Map<String, Object?> verificationResponse = {
    'verified': false,
    'expired': true,
    'retryAfterSeconds': 12,
  };
  Map<String, Object?> resendResponse = {'sent': true, 'retryAfterSeconds': 60};
  Map<String, Object?>? verificationRequest;
  Map<String, Object?>? resendRequest;
  AccountApiException? verificationError;

  @override
  Future<Map<String, Object?>> verificationStatus(
    Map<String, Object?> request,
  ) async {
    verificationRequest = request;
    if (verificationError != null) throw verificationError!;
    return verificationResponse;
  }

  @override
  Future<Map<String, Object?>> resendVerification(
    Map<String, Object?> request,
  ) async {
    resendRequest = request;
    return resendResponse;
  }

  Map<String, Object?> registerResponse = const {'userId': 'server-user'};
  Map<String, Object?> refreshResponse = const {
    'accessToken': 'access-token',
    'refreshToken': 'refresh-token',
    'userId': 'server-user',
    'deviceId': 'server-device',
  };
  List<Map<String, Object?>> sessionsResponse = const [];
  Map<String, Object?> sessionDetailResponse = const {};
  Map<String, Object?> lastLoginResponse = const {
    'occurredAt': null,
    'deviceId': null,
  };
  List<Map<String, Object?>> securityAuditResponse = const [];
  List<Map<String, Object?>> devicesResponse = const [];
  AccountApiException? loginError;
  AccountApiException? logoutError;
  AccountApiException? refreshError;
  AccountApiException? sessionsError;
  AccountApiException? devicesError;
  AccountApiException? fcmError;
  AccountApiException? revokeSessionError;
  AccountApiException? auditError;
  String? updatedFcmDeviceId;
  String? revokedDeviceId;
  String? passwordResetEmail;
  String? resetToken;
  int? sessionLimit;
  String? sessionBefore;
  bool? sessionActiveOnly;
  int? auditLimit;
  int? auditBefore;
  int sessionCalls = 0;
  int fcmCalls = 0;
  Completer<void>? fcmStarted;
  Completer<void>? fcmCompleter;
  Completer<List<Map<String, Object?>>>? sessionsCompleter;
  List<Completer<List<Map<String, Object?>>>> sessionCompleters = [];
  Completer<Map<String, Object?>>? loginCompleter;
  Completer<void>? loginStarted;

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async {
    if (devicesError != null) throw devicesError!;
    return devicesResponse;
  }

  @override
  Future<Map<String, Object?>> enroll(Map<String, Object?> request) async =>
      const {
        'deviceId': 'server-device',
        'accessToken': 'access-token',
        'refreshToken': 'refresh-token',
        'userId': 'server-user',
      };

  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async {
    if (loginError != null) throw loginError!;
    if (loginStarted != null && !loginStarted!.isCompleted) {
      loginStarted!.complete();
    }
    if (loginCompleter != null) return loginCompleter!.future;
    return const {
      'tokens': {
        'accessToken': 'access-token',
        'refreshToken': 'refresh-token',
        'userId': 'server-user',
        'deviceId': 'server-device',
      },
    };
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    passwordResetEmail = email;
  }

  @override
  Future<void> resetPassword(String token, String password) async {
    resetToken = token;
  }

  @override
  Future<void> logout(String accessToken) async {
    if (logoutError != null) throw logoutError!;
  }

  @override
  Future<Map<String, Object?>> refresh(String refreshToken) async {
    if (refreshError != null) throw refreshError!;
    return refreshResponse;
  }

  @override
  Future<Map<String, Object?>> register(Map<String, Object?> request) async =>
      registerResponse;

  @override
  Future<void> revokeDevice(String accessToken, String deviceId) async =>
      revokedDeviceId = deviceId;

  @override
  Future<void> revokeSession(String accessToken, String sessionId) async {
    if (revokeSessionError != null) throw revokeSessionError!;
  }

  @override
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) async {
    if (sessionsError != null) throw sessionsError!;
    sessionCalls++;
    sessionLimit = limit;
    sessionBefore = before;
    sessionActiveOnly = activeOnly;
    if (sessionCompleters.isNotEmpty) {
      return sessionCompleters.removeAt(0).future;
    }
    return sessionsCompleter?.future ?? sessionsResponse;
  }

  @override
  Future<Map<String, Object?>> sessionDetail(
    String accessToken,
    String sessionId,
  ) async => sessionDetailResponse;

  @override
  Future<Map<String, Object?>> lastLogin(String accessToken) async =>
      lastLoginResponse;

  @override
  Future<List<Map<String, Object?>>> securityAudit(
    String accessToken, {
    int limit = 50,
    int? before,
  }) async {
    if (auditError != null) throw auditError!;
    auditLimit = limit;
    auditBefore = before;
    return securityAuditResponse;
  }

  @override
  Future<void> updateFcmToken(
    String accessToken,
    String deviceId,
    String? fcmToken,
  ) async {
    fcmCalls++;
    updatedFcmDeviceId = deviceId;
    fcmStarted?.complete();
    if (fcmCompleter != null) await fcmCompleter!.future;
    if (fcmError != null) throw fcmError!;
  }

  @override
  Future<void> verifyEmail(String token) async {}
}
