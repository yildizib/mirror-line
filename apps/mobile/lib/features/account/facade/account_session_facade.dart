import 'dart:async';

import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_device_association_store.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';

enum SourceSelfUnpairOutcome {
  success,
  denied,
  uncertain,
  unavailable,
  cleanup,
  superseded,
}

class AccountSessionFacade {
  AccountSessionFacade({
    required this.gateway,
    required this.tokenStore,
    this.associationStore,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AccountApiGateway gateway;
  final AccountTokenStore tokenStore;
  final AccountDeviceAssociationStore? associationStore;
  final DateTime Function() _clock;
  final Expando<_SourceSelection> _sourceSelections = Expando();
  _ConfirmedSelfUnpair? _confirmedSelfUnpair;
  _RevokedAssociationEvidence? _revokedAssociation;
  final _sessionChanges = StreamController<void>.broadcast(sync: true);
  final _authenticatedSessionCommitted = StreamController<void>.broadcast(
    sync: true,
  );
  int? _committedEnrollmentEpoch;
  int? _committedEnrollmentGeneration;

  /// Signals local authentication or token-mutation intent, not remote roles.
  Stream<void> get sessionChanges => _sessionChanges.stream;

  /// A completed login or key-installed enrollment; carries no credentials.
  Stream<void> get authenticatedSessionCommitted =>
      _authenticatedSessionCommitted.stream;
  void dispose() {
    _sessionChanges.close();
    _authenticatedSessionCommitted.close();
  }

  void _signalAuthenticatedSessionCommitted() {
    if (!_authenticatedSessionCommitted.isClosed) {
      _authenticatedSessionCommitted.add(null);
    }
  }

  void _signalSessionChange() {
    if (!_sessionChanges.isClosed) _sessionChanges.add(null);
  }

  int _advanceAuthEpoch() {
    final epoch = ++_authEpoch;
    _signalSessionChange();
    return epoch;
  }

  int _authEpoch = 0;
  int _tokenGeneration = 0;
  int _sessionFenceRevision = 0;
  int _tokenMutationsPending = 0;
  Future<void> _tokenQueue = Future.value();
  Future<AccountResult<AccountTokenSet>>? _refreshInFlight;
  Future<_SignOutResult>? _signOutInFlight;
  int? _signOutEpoch;
  _RevocationLineage _revocationLineage = _RevocationLineage();
  String? _pendingEnrollmentToken;
  String? _pendingEnrollmentEmail;
  int? _pendingEnrollmentEpoch;
  String? _enrollmentEmail;
  int? _enrollmentEpoch;

  /// Injectable time source reserved for expiry-aware UI refresh policies.
  DateTime now() => _clock();

  Future<AccountResult<AccountRegistration>> register(
    AccountCredentials credentials,
  ) => _guard(_AccountOperation.registration, () async {
    final body = await gateway.register({
      'email': credentials.email,
      'password': credentials.password,
    });
    return AccountRegistration(_requiredString(body, 'userId'));
  });

  Future<AccountResult<void>> verifyEmail(String token) =>
      _guard(_AccountOperation.verification, () => gateway.verifyEmail(token));

  Future<AccountResult<EmailVerificationStatus>> verificationStatus(
    AccountCredentials credentials,
  ) => _guard(_AccountOperation.verification, () async {
    final body = await gateway.verificationStatus({
      'email': credentials.email,
      'password': credentials.password,
    });
    final verified = body['verified'];
    final expired = body['expired'];
    final retry = body['retryAfterSeconds'];
    if (verified is! bool || expired is! bool || retry is! int || retry < 0) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    return EmailVerificationStatus(
      verified: verified,
      expired: expired,
      retryAfterSeconds: retry,
    );
  });

  Future<AccountResult<EmailVerificationResend>> resendVerification(
    AccountCredentials credentials,
  ) => _guard(_AccountOperation.verification, () async {
    final body = await gateway.resendVerification({
      'email': credentials.email,
      'password': credentials.password,
    });
    final sent = body['sent'];
    final retry = body['retryAfterSeconds'];
    if (sent is! bool || retry is! int || retry < 0) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    return EmailVerificationResend(sent: sent, retryAfterSeconds: retry);
  });

  Future<AccountResult<String>> changeRegistrationEmail(
    AccountCredentials credentials,
    String newEmail,
  ) => _guard(_AccountOperation.verification, () async {
    final body = await gateway.changeRegistrationEmail({
      'email': credentials.email,
      'password': credentials.password,
      'newEmail': newEmail,
    });
    if (body['sent'] != true ||
        body['retryAfterSeconds'] is! int ||
        (body['retryAfterSeconds'] as int) < 0) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    return newEmail.trim().toLowerCase();
  });

  Future<AccountResult<LoginOutcome>> login(
    AccountCredentials credentials, {
    String? deviceId,
  }) {
    final epoch = _advanceAuthEpoch();
    _revokedAssociation = null;
    return _guard(_AccountOperation.login, () async {
      final email = credentials.email.trim().toLowerCase();
      final store = associationStore;
      final association = store == null ? null : await store.read();
      if (epoch != _authEpoch) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final matched = association?.email == email ? association : null;
      final requestedDevice = deviceId ?? matched?.deviceId;
      final Map<String, Object?> body;
      try {
        body = await gateway.login({
          'email': credentials.email,
          'password': credentials.password,
          'deviceId': ?requestedDevice,
        });
      } on AccountApiException catch (error) {
        if (epoch == _authEpoch &&
            deviceId == null &&
            matched != null &&
            error.code == 'DEVICE_REVOKED' &&
            error.statusCode == 403) {
          _revokedAssociation = _RevokedAssociationEvidence(matched, epoch);
        }
        rethrow;
      }
      if (epoch != _authEpoch) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final tokens = body['tokens'];
      if (tokens is Map) {
        final tokenSet = _tokens(Map<String, Object?>.from(tokens));
        if ((requestedDevice != null && tokenSet.deviceId != requestedDevice) ||
            (matched != null && tokenSet.userId != matched.userId)) {
          throw const AccountApiException('MALFORMED_RESPONSE');
        }
        await _writeIfCurrent(epoch, tokenSet);
        if (requestedDevice != null) {
          await _saveAssociationIfCurrent(
            epoch,
            AccountDeviceAssociation(email, tokenSet.userId, tokenSet.deviceId),
          );
        }
        final fence = await captureAuthenticatedSession(
          userId: tokenSet.userId,
          deviceId: tokenSet.deviceId,
        );
        if (fence != null &&
            epoch == _authEpoch &&
            authenticatedSessionInMemoryCurrent(fence)) {
          _signalAuthenticatedSessionCommitted();
        }
        return AuthenticatedLogin(tokenSet);
      }
      final enrollment = body['enrollment'];
      if (enrollment is Map) {
        if (requestedDevice != null) {
          throw const AccountApiException('DEVICE_REVOKED');
        }
        final value = Map<String, Object?>.from(enrollment);
        final enrollmentToken = _requiredString(value, 'enrollmentToken');
        _pendingEnrollmentToken = enrollmentToken;
        _pendingEnrollmentEmail = email;
        _pendingEnrollmentEpoch = epoch;
        return EnrollmentRequiredLogin(
          DeviceEnrollmentChallenge(
            enrollmentToken: enrollmentToken,
            challenge: _requiredString(value, 'enrollmentChallenge'),
          ),
        );
      }
      throw const AccountApiException('MALFORMED_RESPONSE');
    });
  }

  /// User-directed re-enrollment after password-authenticated login confirmed
  /// the stored device is revoked. Existing identity and keys remain intact.
  Future<AccountResult<LoginOutcome>> loginForRevokedDeviceEnrollment(
    AccountCredentials credentials,
  ) async {
    final evidence = _revokedAssociation;
    final email = credentials.email.trim().toLowerCase();
    if (evidence == null ||
        evidence.epoch != _authEpoch ||
        evidence.association.email != email) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.unavailable),
      );
    }
    final epoch = _advanceAuthEpoch();
    _revokedAssociation = null;
    return _guard(_AccountOperation.login, () async {
      final current = await associationStore?.read();
      if (epoch != _authEpoch ||
          current == null ||
          current.email != evidence.association.email ||
          current.userId != evidence.association.userId ||
          current.deviceId != evidence.association.deviceId) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final body = await gateway.login({
        'email': credentials.email,
        'password': credentials.password,
      });
      if (epoch != _authEpoch) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final enrollment = body['enrollment'];
      if (enrollment is! Map || body['tokens'] != null) {
        throw const AccountApiException('MALFORMED_RESPONSE');
      }
      final value = Map<String, Object?>.from(enrollment);
      final token = _requiredString(value, 'enrollmentToken');
      final challenge = _requiredString(value, 'enrollmentChallenge');
      _pendingEnrollmentToken = token;
      _pendingEnrollmentEmail = email;
      _pendingEnrollmentEpoch = epoch;
      return EnrollmentRequiredLogin(
        DeviceEnrollmentChallenge(enrollmentToken: token, challenge: challenge),
      );
    });
  }

  /// Deliberately returns the same accepted result for known and unknown
  /// emails; the server is the authority that prevents account enumeration.
  Future<AccountResult<void>> requestPasswordReset(String email) => _guard(
    _AccountOperation.passwordReset,
    () => gateway.requestPasswordReset(email),
  );

  Future<AccountResult<void>> resetPassword({
    required String token,
    required String password,
  }) => _guard(
    _AccountOperation.passwordReset,
    () => gateway.resetPassword(token, password),
  );

  Future<AccountResult<AccountTokenSet>> enroll(
    DeviceEnrollmentRequest request,
  ) {
    final previousEpoch = _authEpoch;
    final epoch = _advanceAuthEpoch();
    final staleChallenge =
        request.enrollmentToken == _pendingEnrollmentToken &&
        _pendingEnrollmentEpoch != previousEpoch;
    _enrollmentEpoch = epoch;
    _enrollmentEmail =
        request.enrollmentToken == _pendingEnrollmentToken &&
            _pendingEnrollmentEpoch == previousEpoch
        ? _pendingEnrollmentEmail
        : null;
    _pendingEnrollmentToken = null;
    _pendingEnrollmentEmail = null;
    return _guard(_AccountOperation.enrollment, () async {
      if (staleChallenge) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final body = await gateway.enroll({
        'enrollmentToken': request.enrollmentToken,
        'role': request.role,
        'platform': request.platform,
        'appVersion': request.appVersion,
        'displayName': request.displayName,
        'signingPublicKey': request.signingPublicKey,
        'encryptionPublicKey': request.encryptionPublicKey,
        'proofSignature': request.proofSignature,
      });
      final tokens = _tokens(body);
      await _writeIfCurrent(epoch, tokens);
      return tokens;
    });
  }

  Future<AccountResult<AccountTokenSet>> refresh() {
    if (_refreshInFlight != null) return _refreshInFlight!;
    _sessionFenceRevision++;
    final refresh = _refreshInFlight = _refreshImpl().whenComplete(
      () => _refreshInFlight = null,
    );
    _signalSessionChange();
    return refresh;
  }

  Future<AccountResult<AccountTokenSet>> _refreshImpl() async {
    final epoch = _authEpoch;
    late final _TokenSnapshot snapshot;
    try {
      snapshot = await _readSnapshot();
    } catch (_) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    final saved = snapshot.tokens;
    if (saved == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.sessionExpired),
      );
    }
    final result = await _guard(_AccountOperation.refresh, () async {
      final rotated = _tokens(await gateway.refresh(saved.refreshToken));
      if (rotated.userId != saved.userId ||
          rotated.deviceId != saved.deviceId) {
        await _clearIfGeneration(snapshot.generation);
        throw const AccountApiException('MALFORMED_RESPONSE');
      }
      await _writeIfCurrent(
        epoch,
        rotated,
        expectedTokenGeneration: snapshot.generation,
      );
      return rotated;
    });
    return _withStaleTokenCleanup(result, snapshot.generation);
  }

  Future<AccountResult<void>> logout() async {
    final result = await _signOut();
    return result.failure == null
        ? const AccountSuccess(null)
        : AccountFailureResult(result.failure!);
  }

  Future<SignOutOutcome> confirmLogout() async => (await _signOut()).outcome;

  Future<_SignOutResult> _signOut() {
    if (_signOutInFlight != null && _signOutEpoch == _authEpoch) {
      return _signOutInFlight!;
    }
    final epoch = _advanceAuthEpoch();
    _signOutEpoch = epoch;
    final future = _signOutImpl(epoch, _revocationLineage);
    _signOutInFlight = future;
    future.whenComplete(() {
      if (identical(_signOutInFlight, future)) {
        _signOutInFlight = null;
        _signOutEpoch = null;
      }
    });
    return future;
  }

  Future<_SignOutResult> _signOutImpl(
    int epoch,
    _RevocationLineage lineage,
  ) async {
    AccountTokenSet? saved;
    try {
      final taken = await _takeTokensForLogout(epoch, lineage);
      saved = taken.tokens;
      if (!taken.current && saved == null) {
        return const _SignOutResult(SignOutOutcome.superseded);
      }
    } catch (_) {
      lineage.unconfirmed = true;
      if (epoch != _authEpoch) {
        return const _SignOutResult(SignOutOutcome.superseded);
      }
      return const _SignOutResult(
        SignOutOutcome.localClearFailed,
        AccountFailure(AccountFailureCode.network),
      );
    }
    try {
      if (saved != null) {
        await gateway.logout(saved.accessToken);
        lineage.pending--;
      }
    } on AccountApiException catch (error) {
      if (saved != null) lineage.pending--;
      lineage.unconfirmed = true;
      if (epoch != _authEpoch) {
        return const _SignOutResult(SignOutOutcome.superseded);
      }
      return _SignOutResult(
        SignOutOutcome.remoteUnconfirmed,
        _failure(error, _AccountOperation.logout),
      );
    } catch (_) {
      if (saved != null) lineage.pending--;
      lineage.unconfirmed = true;
      if (epoch != _authEpoch) {
        return const _SignOutResult(SignOutOutcome.superseded);
      }
      return const _SignOutResult(
        SignOutOutcome.remoteUnconfirmed,
        AccountFailure(AccountFailureCode.network),
      );
    }
    if (epoch != _authEpoch) {
      return const _SignOutResult(SignOutOutcome.superseded);
    }
    if (lineage.unconfirmed || lineage.pending != 0) {
      return const _SignOutResult(SignOutOutcome.remoteUnconfirmed);
    }
    return const _SignOutResult(SignOutOutcome.signedOut);
  }

  /// Removes a locally unusable session after post-registration key storage
  /// fails. The UI cannot use this primitive directly.
  Future<void> clearLocalSession() async {
    _advanceAuthEpoch();
    await _withTokenMutation(() async {
      _tokenGeneration++;
      await tokenStore.clear();
    });
  }

  /// Opaque current-session marker for read-only operations. A transition or
  /// token rotation invalidates it, including logout followed by the same login.
  Future<AuthenticatedSessionFence?> captureAuthenticatedSession({
    required String userId,
    required String deviceId,
  }) => _withTokenLock(() async {
    final epoch = _authEpoch;
    final generation = _tokenGeneration;
    final revision = _sessionFenceRevision;
    if (_tokenMutationsPending != 0 || _refreshInFlight != null) return null;
    final tokens = await tokenStore.read();
    if (epoch != _authEpoch ||
        generation != _tokenGeneration ||
        revision != _sessionFenceRevision ||
        _tokenMutationsPending != 0 ||
        _refreshInFlight != null ||
        tokens == null ||
        tokens.userId != userId ||
        tokens.deviceId != deviceId) {
      return null;
    }
    return AuthenticatedSessionFence._(
      this,
      tokens,
      epoch,
      generation,
      revision,
    );
  });

  /// In-memory fence only: no storage, network, or token-lock access.
  /// External token-store changes and remote revocation are not observable.
  bool authenticatedSessionInMemoryCurrent(AuthenticatedSessionFence fence) =>
      identical(fence._owner, this) &&
      fence._epoch == _authEpoch &&
      fence._generation == _tokenGeneration &&
      fence._revision == _sessionFenceRevision &&
      _tokenMutationsPending == 0 &&
      _refreshInFlight == null;

  Future<bool> authenticatedSessionCurrent(AuthenticatedSessionFence fence) =>
      _withTokenLock(() async {
        if (!authenticatedSessionInMemoryCurrent(fence)) {
          return false;
        }
        final current = await tokenStore.read();
        return authenticatedSessionInMemoryCurrent(fence) &&
            _sameTokens(current, fence._tokens);
      });

  Future<AccountSessionLease?> leaseFor(AccountTokenSet tokens) =>
      _withTokenLock(() async {
        final current = await tokenStore.read();
        if (_enrollmentEpoch != _authEpoch || !_sameTokens(current, tokens)) {
          return null;
        }
        return AccountSessionLease._(
          tokens,
          _tokenGeneration,
          _authEpoch,
          _enrollmentEmail,
        );
      });

  Future<void> completeEnrollment(AccountSessionLease lease) async {
    await _withTokenLock(() async {
      if (lease._epoch != _authEpoch ||
          lease._generation != _tokenGeneration ||
          !_sameTokens(await tokenStore.read(), lease._tokens)) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
      final email = lease._email;
      if (email != null) {
        await _writeAssociation(
          lease._epoch,
          AccountDeviceAssociation(
            email,
            lease._tokens.userId,
            lease._tokens.deviceId,
          ),
        );
      }
      if (lease._epoch != _authEpoch) {
        throw const AccountApiException('AUTH_SESSION_EXPIRED');
      }
    });
    final fence = await captureAuthenticatedSession(
      userId: lease._tokens.userId,
      deviceId: lease._tokens.deviceId,
    );
    if (fence != null &&
        lease._epoch == _authEpoch &&
        lease._generation == _tokenGeneration &&
        (_committedEnrollmentEpoch != lease._epoch ||
            _committedEnrollmentGeneration != lease._generation) &&
        authenticatedSessionInMemoryCurrent(fence)) {
      _committedEnrollmentEpoch = lease._epoch;
      _committedEnrollmentGeneration = lease._generation;
      _signalAuthenticatedSessionCommitted();
    }
  }

  /// Clears only the session written by the enrollment that owns [lease].
  /// A later login/refresh must retain its newer credentials.
  Future<void> clearLocalSessionIfLeaseCurrent(AccountSessionLease lease) =>
      _withTokenMutation(() async {
        if (lease._generation != _tokenGeneration ||
            !_sameTokens(await tokenStore.read(), lease._tokens)) {
          return;
        }
        await tokenStore.clear();
        _tokenGeneration++;
      });

  /// Used by authenticated feature facades after an expired response.
  /// Share the account token lock so a later login cannot be cleared.
  Future<void> clearLocalSessionIfCurrent(AccountTokenSet tokens) =>
      _withTokenMutation(() async {
        if (!_sameTokens(await tokenStore.read(), tokens)) return;
        await tokenStore.clear();
        _tokenGeneration++;
      });

  Future<AccountResult<List<AccountSession>>> listSessions() => _authorized(
    _AccountOperation.session,
    (token) async =>
        (await gateway.sessions(token)).map(_session).toList(growable: false),
  );

  Future<AccountResult<AccountPage<AccountSession>>> sessionHistory({
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) {
    if (!_validLimit(limit) || (before?.isEmpty ?? false)) {
      return _validationFailure();
    }
    return _authorized(_AccountOperation.session, (token) async {
      final items = (await gateway.sessions(
        token,
        limit: limit,
        before: before,
        activeOnly: activeOnly,
      )).map(_session).toList(growable: false);
      return AccountPage(
        items: items,
        nextCursor: items.length == limit ? items.last.sessionId : null,
      );
    });
  }

  Future<AccountResult<AccountSession>> sessionDetail(String sessionId) =>
      _authorized(
        _AccountOperation.session,
        (token) async =>
            _session(await gateway.sessionDetail(token, sessionId)),
      );

  Future<AccountResult<AccountLastLogin>> lastLogin() => _authorized(
    _AccountOperation.session,
    (token) async => _lastLogin(await gateway.lastLogin(token)),
  );

  Future<AccountResult<AccountPage<AccountAuditEvent>>> securityAudit({
    int limit = 50,
    int? before,
  }) {
    if (!_validLimit(limit) || (before != null && before <= 0)) {
      return _validationFailure();
    }
    return _authorized(_AccountOperation.session, (token) async {
      final items = (await gateway.securityAudit(
        token,
        limit: limit,
        before: before,
      )).map(_audit).toList(growable: false);
      return AccountPage(
        items: items,
        nextCursor: items.length == limit ? '${items.last.id}' : null,
      );
    });
  }

  Future<AccountResult<void>> revokeSession(String sessionId) async {
    final result = await _authorized(
      _AccountOperation.session,
      (token) => gateway.revokeSession(token, sessionId),
    );
    return result;
  }

  Future<AccountResult<List<AccountDevice>>> listDevices() => _authorized(
    _AccountOperation.device,
    (token) async =>
        (await gateway.devices(token)).map(_device).toList(growable: false),
  );

  Future<AccountResult<List<RegisteredDeviceView>>> registeredDevices() async {
    final epoch = _authEpoch;
    final snapshot = await _safeSnapshot();
    if (snapshot == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    final saved = snapshot.tokens;
    if (saved == null || epoch != _authEpoch) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.sessionExpired),
      );
    }
    final result = await _authorizedSnapshot(
      _AccountOperation.device,
      snapshot,
      (token) async {
        final bodies = await gateway.devices(token);
        final ids = bodies
            .map((body) => _requiredString(body, 'deviceId'))
            .toList();
        if (ids.toSet().length != ids.length) {
          throw const AccountApiException('MALFORMED_RESPONSE');
        }
        final sensitiveIdentifiers = [
          ...ids,
          saved.deviceId,
          saved.userId,
          saved.accessToken,
          saved.refreshToken,
        ];
        return List<RegisteredDeviceView>.unmodifiable(
          bodies.map((body) {
            final id = _requiredString(body, 'deviceId');
            final view = RegisteredDeviceView(
              displayName: _deviceDisplayName(
                body['displayName'],
                sensitiveIdentifiers,
              ),
              role: switch (body['role']) {
                'MAIN' => RegisteredDeviceRole.main,
                'SOURCE' => RegisteredDeviceRole.source,
                _ => RegisteredDeviceRole.unknown,
              },
              status: switch (body['status']) {
                'ACTIVE' => RegisteredDeviceStatus.active,
                'PENDING' => RegisteredDeviceStatus.pending,
                'RETIRED' => RegisteredDeviceStatus.retired,
                'REVOKED' => RegisteredDeviceStatus.revoked,
                _ => RegisteredDeviceStatus.unknown,
              },
              createdAt: _date(body, 'createdAt'),
              isCurrentDevice: id == saved.deviceId,
            );
            _sourceSelections[view] = _SourceSelection(id, saved, epoch);
            return view;
          }),
        );
      },
    );
    try {
      final current = await _readSnapshot();
      if (epoch != _authEpoch ||
          snapshot.generation != current.generation ||
          !_sameTokens(current.tokens, saved)) {
        // A rotation can supersede this request without expiring the account.
        // Never return its data, but do not force reauthentication for it.
        return const AccountFailureResult(
          AccountFailure(AccountFailureCode.unavailable),
        );
      }
    } catch (_) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    return result;
  }

  /// Resolves display-only names for an authenticated Main's exact Sources.
  /// Failure to validate the account or device list is not a missing name.
  Future<Map<String, String?>> resolveActiveSourceLabels({
    required String userId,
    required String deviceId,
    required Set<String> sourceDeviceIds,
  }) async {
    final fence = await captureAuthenticatedSession(
      userId: userId,
      deviceId: deviceId,
    );
    if (fence == null) throw StateError('Source labels unavailable');
    final result = await registeredDevices();
    if (result is! AccountSuccess<List<RegisteredDeviceView>> ||
        !await authenticatedSessionCurrent(fence)) {
      throw StateError('Source labels unavailable');
    }
    final currentMain = result.value.where(
      (view) =>
          view.isCurrentDevice &&
          view.role == RegisteredDeviceRole.main &&
          view.status == RegisteredDeviceStatus.active,
    );
    if (currentMain.length != 1) {
      throw StateError('Source labels unavailable');
    }
    final labels = <String, String?>{
      for (final id in sourceDeviceIds) id: null,
    };
    for (final view in result.value) {
      final selection = _sourceSelections[view];
      if (selection == null ||
          selection.epoch != fence._epoch ||
          !_sameTokens(selection.tokens, fence._tokens)) {
        throw StateError('Source labels unavailable');
      }
      if (sourceDeviceIds.contains(selection.id) &&
          view.role == RegisteredDeviceRole.source &&
          view.status == RegisteredDeviceStatus.active &&
          !view.isCurrentDevice) {
        labels[selection.id] = view.displayName;
      }
    }
    if (!await authenticatedSessionCurrent(fence)) {
      throw StateError('Source labels unavailable');
    }
    return Map.unmodifiable(labels);
  }

  static String? _deviceDisplayName(Object? value, List<String> identifiers) {
    if (value is! String) return null;
    // Reject controls before trimming, including whitespace controls.
    if (RegExp(
      r'[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]',
    ).hasMatch(value)) {
      return null;
    }
    final name = value.trim();
    if (name.isEmpty || name.length > 80) return null;
    final lower = name.toLowerCase();
    if (identifiers.any(
          (id) => id.isNotEmpty && lower.contains(id.toLowerCase()),
        ) ||
        RegExp(
          r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
          caseSensitive: false,
        ).hasMatch(name) ||
        RegExp(r'[a-z0-9_-]{20,}', caseSensitive: false).hasMatch(name) ||
        RegExp(
          r'\b(bearer|token|password|secret|signature|ciphertext)\b',
          caseSensitive: false,
        ).hasMatch(name)) {
      return null;
    }
    return name;
  }

  Future<AccountResult<void>> updateOwnFcmToken(String? fcmToken) async {
    final snapshot = await _safeSnapshot();
    if (snapshot == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    final saved = snapshot.tokens;
    if (saved == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.sessionExpired),
      );
    }
    return _authorizedSnapshot(
      _AccountOperation.device,
      snapshot,
      (token) => gateway.updateFcmToken(token, saved.deviceId, fcmToken),
    );
  }

  Future<AccountResult<void>> revokeDevice(String deviceId) async {
    final epoch = _authEpoch;
    final snapshot = await _safeSnapshot();
    if (snapshot == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    final saved = snapshot.tokens;
    final result = await _authorizedSnapshot(
      _AccountOperation.device,
      snapshot,
      (token) => gateway.revokeDevice(token, deviceId),
    );
    final code = result is AccountFailureResult ? result.failure.code : null;
    if (saved?.deviceId == deviceId &&
        (result is AccountSuccess ||
            code == AccountFailureCode.deviceRevoked ||
            code == AccountFailureCode.sessionExpired)) {
      try {
        await _clearRevokedDevice(saved!, epoch);
      } catch (_) {
        return const AccountFailureResult(
          AccountFailure(AccountFailureCode.network),
        );
      }
    }
    return result;
  }

  /// Removes only an active Source selected from this account's device list.
  Future<AccountResult<void>> removeSelectedSource(
    RegisteredDeviceView view,
    String password,
    String idempotencyKey,
  ) async {
    final selection = _sourceSelections[view];
    final endpoint = gateway;
    if (selection == null ||
        password.isEmpty ||
        idempotencyKey.isEmpty ||
        endpoint is! SourceRemovalGateway ||
        view.isCurrentDevice ||
        view.role != RegisteredDeviceRole.source ||
        view.status != RegisteredDeviceStatus.active) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.validation),
      );
    }
    final snapshot = await _safeSnapshot();
    if (snapshot == null ||
        selection.epoch != _authEpoch ||
        !_sameTokens(snapshot.tokens, selection.tokens)) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.unavailable),
      );
    }
    return _authorizedSnapshot(_AccountOperation.device, snapshot, (
      token,
    ) async {
      final devices = await gateway.devices(token);
      final current = await _readSnapshot();
      if (selection.epoch != _authEpoch ||
          current.generation != snapshot.generation ||
          !_sameTokens(current.tokens, selection.tokens)) {
        throw const AccountApiException('ACCOUNT_CHANGED');
      }
      final mains = devices.where(
        (d) =>
            d['deviceId'] == selection.tokens.deviceId &&
            d['role'] == 'MAIN' &&
            d['status'] == 'ACTIVE',
      );
      final sources = devices.where(
        (d) =>
            d['deviceId'] == selection.id &&
            d['role'] == 'SOURCE' &&
            d['status'] == 'ACTIVE',
      );
      if (mains.length != 1 || sources.length != 1) {
        throw const AccountApiException('AUTH_FORBIDDEN');
      }
      await (endpoint as SourceRemovalGateway).removeSource(
        token,
        selection.id,
        password: password,
        idempotencyKey: idempotencyKey,
      );
    });
  }

  /// Remove only the current active Source; never infer success from 401.
  Future<SourceSelfUnpairOutcome> removeCurrentSource(
    String password,
    String idempotencyKey,
  ) async {
    final endpoint = gateway;
    if (_confirmedSelfUnpair != null) return SourceSelfUnpairOutcome.cleanup;
    if (password.isEmpty ||
        idempotencyKey.isEmpty ||
        endpoint is! SourceSelfUnpairGateway) {
      return SourceSelfUnpairOutcome.unavailable;
    }
    final epoch = _authEpoch;
    final snapshot = await _safeSnapshot();
    final saved = snapshot?.tokens;
    if (snapshot == null || saved == null || epoch != _authEpoch) {
      return SourceSelfUnpairOutcome.unavailable;
    }
    try {
      final devices = await gateway.devices(saved.accessToken);
      final matches = devices.where((d) => d['deviceId'] == saved.deviceId);
      final current = await _readSnapshot();
      if (epoch != _authEpoch ||
          current.generation != snapshot.generation ||
          !_sameTokens(current.tokens, saved)) {
        return SourceSelfUnpairOutcome.superseded;
      }
      if (matches.length != 1 ||
          matches.single['role'] != 'SOURCE' ||
          matches.single['status'] != 'ACTIVE') {
        return SourceSelfUnpairOutcome.unavailable;
      }
      await (endpoint as SourceSelfUnpairGateway).removeCurrentSource(
        saved.accessToken,
        saved.deviceId,
        password: password,
        idempotencyKey: idempotencyKey,
      );
    } on AccountApiException catch (error) {
      if (epoch != _authEpoch) return SourceSelfUnpairOutcome.superseded;
      if (error.code == 'AUTH_FORBIDDEN' && error.statusCode == 403) {
        return SourceSelfUnpairOutcome.denied;
      }
      return SourceSelfUnpairOutcome.uncertain;
    } catch (_) {
      return epoch == _authEpoch
          ? SourceSelfUnpairOutcome.uncertain
          : SourceSelfUnpairOutcome.superseded;
    }
    _confirmedSelfUnpair = _ConfirmedSelfUnpair(
      saved.userId,
      saved.deviceId,
      epoch,
    );
    return finishConfirmedSelfUnpairCleanup();
  }

  /// Retry only local cleanup for an already confirmed server revocation.
  Future<SourceSelfUnpairOutcome> finishConfirmedSelfUnpairCleanup() async {
    final confirmed = _confirmedSelfUnpair;
    if (confirmed == null) return SourceSelfUnpairOutcome.unavailable;
    final epoch = confirmed.epoch;
    try {
      final outcome = await _withTokenMutation(() async {
        final current = await tokenStore.read();
        if (epoch != _authEpoch ||
            current?.userId != confirmed.userId ||
            current?.deviceId != confirmed.deviceId) {
          return SourceSelfUnpairOutcome.superseded;
        }
        final association = await associationStore?.read();
        if (epoch != _authEpoch) {
          return SourceSelfUnpairOutcome.superseded;
        }
        final matching =
            association != null &&
            association.userId == confirmed.userId &&
            association.deviceId == confirmed.deviceId;
        if (matching) await associationStore!.clear();
        if (epoch != _authEpoch) {
          return SourceSelfUnpairOutcome.superseded;
        }
        try {
          await tokenStore.clear();
        } catch (_) {
          if (matching && epoch == _authEpoch) {
            await associationStore!.write(association);
          }
          rethrow;
        }
        _tokenGeneration++;
        if (epoch != _authEpoch) return SourceSelfUnpairOutcome.superseded;
        return SourceSelfUnpairOutcome.success;
      });
      if (outcome != SourceSelfUnpairOutcome.cleanup &&
          identical(_confirmedSelfUnpair, confirmed)) {
        _confirmedSelfUnpair = null;
      }
      return outcome;
    } catch (_) {
      return SourceSelfUnpairOutcome.cleanup;
    }
  }

  Future<bool> isCurrentDevice(String deviceId) async =>
      (await _readSnapshot()).tokens?.deviceId == deviceId;

  Future<AccountResult<T>> _authorized<T>(
    _AccountOperation operation,
    Future<T> Function(String accessToken) request,
  ) async {
    final snapshot = await _safeSnapshot();
    if (snapshot == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
    return _authorizedSnapshot(operation, snapshot, request);
  }

  Future<AccountResult<T>> _authorizedSnapshot<T>(
    _AccountOperation operation,
    _TokenSnapshot snapshot,
    Future<T> Function(String accessToken) request,
  ) async {
    final saved = snapshot.tokens;
    if (saved == null) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.sessionExpired),
      );
    }
    final result = await _guard(operation, () => request(saved.accessToken));
    return _withStaleTokenCleanup(result, snapshot.generation);
  }

  Future<AccountResult<T>> _guard<T>(
    _AccountOperation operation,
    Future<T> Function() request,
  ) async {
    try {
      return AccountSuccess(await request());
    } on AccountApiException catch (error) {
      return AccountFailureResult(_failure(error, operation));
    } catch (_) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.network),
      );
    }
  }

  AccountTokenSet _tokens(Map<String, Object?> body) => AccountTokenSet(
    accessToken: _requiredString(body, 'accessToken'),
    refreshToken: _requiredString(body, 'refreshToken'),
    userId: _requiredString(body, 'userId'),
    deviceId: _requiredString(body, 'deviceId'),
  );

  Future<AccountResult<T>> _withStaleTokenCleanup<T>(
    AccountResult<T> result,
    int tokenGeneration,
  ) async {
    final failure = switch (result) {
      AccountFailureResult<T>(failure: final value) => value,
      AccountSuccess<T>() => null,
    };
    if (failure?.code == AccountFailureCode.sessionExpired ||
        failure?.code == AccountFailureCode.deviceRevoked) {
      try {
        await _clearIfGeneration(tokenGeneration);
      } catch (_) {
        return const AccountFailureResult(
          AccountFailure(AccountFailureCode.network),
        );
      }
    }
    return result;
  }

  AccountSession _session(Map<String, Object?> body) => AccountSession(
    sessionId: _requiredString(body, 'sessionId'),
    deviceId: _requiredString(body, 'deviceId'),
    issuedAt: _date(body, 'issuedAt'),
    lastUsedAt: _optionalDate(body, 'lastUsedAt'),
    endedAt: _optionalDate(body, 'endedAt'),
    endReason: _allowedCode(body['endReason'], _reasonCodes),
    expiresAt: _date(body, 'expiresAt'),
    status:
        _allowedCode(body['status'], {'ACTIVE', 'REVOKED', 'EXPIRED'}) ??
        (throw const AccountApiException('MALFORMED_RESPONSE')),
    current: body['status'] == 'ACTIVE' && body['current'] == true,
  );

  AccountDevice _device(Map<String, Object?> body) => AccountDevice(
    deviceId: _requiredString(body, 'deviceId'),
    role: _requiredString(body, 'role'),
    status: _requiredString(body, 'status'),
    displayName: _requiredString(body, 'displayName'),
    createdAt: _date(body, 'createdAt'),
  );

  DateTime _date(Map<String, Object?> body, String field) {
    final value = _requiredString(body, field);
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw const AccountApiException('MALFORMED_RESPONSE');
    return parsed;
  }

  DateTime? _optionalDate(Map<String, Object?> body, String field) {
    final value = body[field];
    if (value == null) return null;
    if (value is! String || value.isEmpty) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw const AccountApiException('MALFORMED_RESPONSE');
    return parsed;
  }

  AccountLastLogin _lastLogin(Map<String, Object?> body) => AccountLastLogin(
    occurredAt: _optionalDate(body, 'occurredAt'),
    deviceId: _safeIdentifier(body['deviceId']),
  );

  AccountAuditEvent _audit(Map<String, Object?> body) {
    final id = body['id'];
    if (id is! int || id <= 0) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    return AccountAuditEvent(
      id: id,
      eventType: _allowedCode(body['eventType'], _auditTypes) ?? 'UNKNOWN',
      result: _allowedCode(body['result'], {'SUCCESS', 'FAILURE'}) ?? 'UNKNOWN',
      occurredAt: _date(body, 'occurredAt'),
      deviceId: _safeIdentifier(body['deviceId']),
      sessionId: _safeIdentifier(body['sessionId']),
      pairingSessionId: _safeIdentifier(body['pairingSessionId']),
      correlationId: _safeIdentifier(body['correlationId']),
      reasonCode: _allowedCode(body['reasonCode'], _reasonCodes),
    );
  }

  static String? _allowedCode(Object? value, Set<String> allowed) =>
      value is String && allowed.contains(value) ? value : null;

  static final _safeUuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  static String? _safeIdentifier(Object? value) =>
      value is String && _safeUuid.hasMatch(value) ? value : null;

  static const _auditTypes = {
    'ACCOUNT_REGISTERED',
    'EMAIL_VERIFIED',
    'LOGIN',
    'LOGIN_ENROLLMENT',
    'PASSWORD_RESET_REQUEST',
    'PASSWORD_RESET',
    'AUTHENTICATION',
    'SESSION_CREATED',
    'SESSION_ENDED',
    'SESSION_REFRESHED',
    'SESSION_LOGOUT',
    'SESSION_REVOKED',
    'DEVICE_REGISTERED',
    'DEVICE_REGISTRATION',
    'DEVICE_REVOKED',
    'DEVICE_ACTION',
    'PAIRING_CREATED',
    'PAIRING_REDEEMED',
    'PAIRING_PROOF_REJECTED',
    'PAIRING_PROOF_ACCEPTED',
    'PAIRING_CONFIRMATION',
    'PAIRING_COMPLETION',
    'PAIRING_CANCELLED',
    'PAIRING_EXPIRED',
    'PAIRING_FAILURE',
    'KEY_ROTATION_STARTED',
    'KEY_ROTATION_ACKNOWLEDGED',
    'KEY_ROTATION_ACTIVATED',
    'KEY_ROTATION_REJECTED',
    'KEY_ROTATION_RECOVERY_REQUIRED',
    'KEY_ROTATION_RECOVERY_CONFIRMED',
    'KEY_ROTATION_OVERLAP_ENDED',
    'KEY_ROTATION_EMERGENCY',
    'RELAY_ACCEPTED',
    'RELAY_REJECTED',
  };

  static const _reasonCodes = {
    'VALIDATION_FAILED',
    'AUTH_INVALID_CREDENTIALS',
    'AUTH_FORBIDDEN',
    'AUTH_SESSION_EXPIRED',
    'DEVICE_REVOKED',
    'DEVICE_NOT_FOUND',
    'DEVICE_LIMIT_REACHED',
    'DEVICE_ROLE_CONFLICT',
    'PAIRING_STATE_INVALID',
    'PAIRING_CODE_USED',
    'PAIRING_CODE_INVALID',
    'PAIRING_CODE_EXPIRED',
    'PAIRING_PROOF_INVALID',
    'PAIRING_NOT_FOUND',
    'SERVICE_UNAVAILABLE',
    'SIGN_OUT',
    'USER_REVOKED',
    'SECURITY_INVALIDATION',
    'EXPIRED',
    'RELAY_POLICY_REJECTED',
    'REPLAY_CONFLICT',
    'KEY_VERSION_INVALID',
    'KEY_ROTATION_CONFLICT',
    'KEY_ROTATION_NOT_DUE',
    'KEY_CONTINUITY_INVALID',
    'KEY_ACK_NOT_REQUIRED',
    'KEY_RECOVERY_REQUIRED',
    'KEY_ACK_INVALID',
    'KEY_ROTATION_NOT_FOUND',
  };

  bool _validLimit(int limit) => limit >= 1 && limit <= 100;

  Future<AccountResult<T>> _validationFailure<T>() async =>
      const AccountFailureResult(AccountFailure(AccountFailureCode.validation));

  String _requiredString(Map<String, Object?> body, String field) {
    final value = body[field];
    if (value is! String || value.isEmpty) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
    return value;
  }

  AccountFailure _failure(
    AccountApiException error,
    _AccountOperation operation,
  ) => AccountFailure(switch (error.code) {
    'VALIDATION_FAILED' => AccountFailureCode.validation,
    'AUTH_INVALID_CREDENTIALS' => AccountFailureCode.invalidCredentials,
    'EMAIL_ALREADY_IN_USE' => AccountFailureCode.emailAlreadyExists,
    'AUTH_FORBIDDEN' =>
      operation == _AccountOperation.login
          ? AccountFailureCode.emailVerificationRequired
          : AccountFailureCode.forbidden,
    // A neutral target-session 404 says nothing about the caller's login.
    'AUTH_SESSION_EXPIRED'
        when operation == _AccountOperation.session &&
            error.statusCode == 404 =>
      AccountFailureCode.sessionNotFound,
    'AUTH_SESSION_EXPIRED' => AccountFailureCode.sessionExpired,
    'DEVICE_REVOKED' => AccountFailureCode.deviceRevoked,
    'DEVICE_NOT_FOUND' => AccountFailureCode.deviceNotFound,
    'DEVICE_LIMIT_REACHED' => AccountFailureCode.deviceLimitReached,
    'MALFORMED_RESPONSE' => AccountFailureCode.malformedResponse,
    'NETWORK_ERROR' => AccountFailureCode.network,
    _ =>
      error.statusCode == 403
          ? AccountFailureCode.forbidden
          : AccountFailureCode.unavailable,
  });

  Future<_TokenSnapshot> _readSnapshot() => _withTokenLock(
    () async => _TokenSnapshot(await tokenStore.read(), _tokenGeneration),
  );

  Future<_TokenSnapshot?> _safeSnapshot() async {
    try {
      return await _readSnapshot();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeIfCurrent(
    int epoch,
    AccountTokenSet tokens, {
    int? expectedTokenGeneration,
  }) => _withTokenMutation(() async {
    if (epoch != _authEpoch ||
        (expectedTokenGeneration != null &&
            expectedTokenGeneration != _tokenGeneration)) {
      throw const AccountApiException('AUTH_SESSION_EXPIRED');
    }
    await tokenStore.write(tokens);
    _tokenGeneration++;
    if (expectedTokenGeneration == null && epoch == _authEpoch) {
      _revocationLineage = _RevocationLineage();
    }
    if (epoch != _authEpoch) {
      throw const AccountApiException('AUTH_SESSION_EXPIRED');
    }
  });

  Future<void> _clearIfGeneration(int generation) =>
      _withTokenMutation(() async {
        if (generation != _tokenGeneration) return;
        await tokenStore.clear();
        _tokenGeneration++;
      });

  Future<void> _saveAssociationIfCurrent(
    int epoch,
    AccountDeviceAssociation association,
  ) => _withTokenLock(() async {
    if (epoch != _authEpoch) {
      throw const AccountApiException('AUTH_SESSION_EXPIRED');
    }
    await _writeAssociation(epoch, association);
  });

  Future<void> _writeAssociation(
    int epoch,
    AccountDeviceAssociation association,
  ) async {
    final store = associationStore;
    if (store == null) return;
    final previous = await store.read();
    if (epoch != _authEpoch) {
      throw const AccountApiException('AUTH_SESSION_EXPIRED');
    }
    await store.write(association);
    if (epoch != _authEpoch) {
      if (previous == null) {
        await store.clear();
      } else {
        await store.write(previous);
      }
      throw const AccountApiException('AUTH_SESSION_EXPIRED');
    }
  }

  Future<void> _clearRevokedDevice(AccountTokenSet revoked, int epoch) =>
      _withTokenMutation(() async {
        if (epoch != _authEpoch) return;
        final current = await tokenStore.read();
        // Refresh changes the token generation, but it cannot restore access
        // to a revoked device. A newer login owns a separate auth epoch.
        if (epoch != _authEpoch ||
            current?.userId != revoked.userId ||
            current?.deviceId != revoked.deviceId) {
          return;
        }
        await tokenStore.clear();
        _tokenGeneration++;
      });

  Future<_TakenTokens> _takeTokensForLogout(
    int epoch,
    _RevocationLineage lineage,
  ) => _withTokenMutation(() async {
    if (epoch != _authEpoch) return const _TakenTokens(false, null);
    final tokens = await tokenStore.read();
    if (epoch != _authEpoch) return const _TakenTokens(false, null);
    if (tokens != null) lineage.pending++;
    try {
      await tokenStore.clear();
    } catch (_) {
      if (tokens != null) lineage.pending--;
      rethrow;
    }
    _tokenGeneration++;
    return _TakenTokens(epoch == _authEpoch, tokens);
  });

  Future<T> _withTokenMutation<T>(Future<T> Function() action) {
    _sessionFenceRevision++;
    _tokenMutationsPending++;
    _signalSessionChange();
    return _withTokenLock(action).whenComplete(() => _tokenMutationsPending--);
  }

  Future<T> _withTokenLock<T>(Future<T> Function() action) {
    final future = _tokenQueue.then((_) => action());
    _tokenQueue = future.then<void>((_) {}, onError: (_, _) {});
    return future;
  }

  bool _sameTokens(AccountTokenSet? left, AccountTokenSet right) =>
      left?.accessToken == right.accessToken &&
      left?.refreshToken == right.refreshToken &&
      left?.userId == right.userId &&
      left?.deviceId == right.deviceId;
}

/// Opaque account-facade-owned marker; it never exposes credentials.
final class AuthenticatedSessionFence {
  const AuthenticatedSessionFence._(
    this._owner,
    this._tokens,
    this._epoch,
    this._generation,
    this._revision,
  );
  final AccountSessionFacade _owner;
  final AccountTokenSet _tokens;
  final int _epoch, _generation, _revision;
}

/// Opaque ownership marker for a specific persisted account session.
class AccountSessionLease {
  const AccountSessionLease._(
    this._tokens,
    this._generation,
    this._epoch,
    this._email,
  );

  final AccountTokenSet _tokens;
  final int _generation;
  final int _epoch;
  final String? _email;
}

class _TokenSnapshot {
  const _TokenSnapshot(this.tokens, this.generation);
  final AccountTokenSet? tokens;
  final int generation;
}

class _TakenTokens {
  const _TakenTokens(this.current, this.tokens);
  final bool current;
  final AccountTokenSet? tokens;
}

class _SignOutResult {
  const _SignOutResult(this.outcome, [this.failure]);
  final SignOutOutcome outcome;
  final AccountFailure? failure;
}

class _RevocationLineage {
  int pending = 0;
  bool unconfirmed = false;
}

enum _AccountOperation {
  registration,
  verification,
  login,
  passwordReset,
  enrollment,
  refresh,
  logout,
  session,
  device,
}

class _SourceSelection {
  const _SourceSelection(this.id, this.tokens, this.epoch);
  final String id;
  final AccountTokenSet tokens;
  final int epoch;
}

class _ConfirmedSelfUnpair {
  const _ConfirmedSelfUnpair(this.userId, this.deviceId, this.epoch);
  final String userId, deviceId;
  final int epoch;
}

class _RevokedAssociationEvidence {
  const _RevokedAssociationEvidence(this.association, this.epoch);
  final AccountDeviceAssociation association;
  final int epoch;
}
