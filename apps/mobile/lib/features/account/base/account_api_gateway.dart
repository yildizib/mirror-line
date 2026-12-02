import 'package:mirrorline/features/account/base/account_http_transport.dart';

class AccountApiException implements Exception {
  const AccountApiException(this.code, {this.statusCode});

  final String code;
  final int? statusCode;
}

abstract interface class AccountApiGateway {
  Future<Map<String, Object?>> register(Map<String, Object?> request);
  Future<void> verifyEmail(String token);
  Future<Map<String, Object?>> verificationStatus(Map<String, Object?> request);
  Future<Map<String, Object?>> resendVerification(Map<String, Object?> request);
  Future<Map<String, Object?>> changeRegistrationEmail(
    Map<String, Object?> request,
  );
  Future<Map<String, Object?>> login(Map<String, Object?> request);
  Future<void> requestPasswordReset(String email);
  Future<void> resetPassword(String token, String password);
  Future<Map<String, Object?>> enroll(Map<String, Object?> request);
  Future<Map<String, Object?>> refresh(String refreshToken);
  Future<void> logout(String accessToken);
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  });
  Future<Map<String, Object?>> sessionDetail(
    String accessToken,
    String sessionId,
  );
  Future<Map<String, Object?>> lastLogin(String accessToken);
  Future<List<Map<String, Object?>>> securityAudit(
    String accessToken, {
    int limit = 50,
    int? before,
  });
  Future<void> revokeSession(String accessToken, String sessionId);
  Future<List<Map<String, Object?>>> devices(String accessToken);
  Future<void> updateFcmToken(
    String accessToken,
    String deviceId,
    String? fcmToken,
  );
  Future<void> revokeDevice(String accessToken, String deviceId);
}

abstract interface class SourceRemovalGateway {
  Future<void> removeSource(
    String accessToken,
    String deviceId, {
    required String password,
    required String idempotencyKey,
  });
}

abstract interface class SourceSelfUnpairGateway {
  Future<void> removeCurrentSource(
    String accessToken,
    String deviceId, {
    required String password,
    required String idempotencyKey,
  });
}

abstract interface class TermsDocumentGateway {
  Future<Map<String, Object?>> currentTerms(String locale);
}

/// HTTP adapter kept behind [AccountApiGateway] so the facade remains
/// deterministic and can be tested without network or platform dependencies.
class HttpAccountApiGateway
    implements
        AccountApiGateway,
        TermsDocumentGateway,
        SourceRemovalGateway,
        SourceSelfUnpairGateway {
  HttpAccountApiGateway(this._transport);

  final AccountHttpTransport _transport;

  @override
  Future<Map<String, Object?>> currentTerms(String locale) =>
      _map('GET', _query('/v1/legal/terms', {'locale': locale}));

  @override
  Future<Map<String, Object?>> register(Map<String, Object?> request) =>
      _map('POST', '/v1/auth/register', body: request);

  @override
  Future<void> verifyEmail(String token) =>
      _empty('POST', '/v1/auth/verify-email', body: {'token': token});

  @override
  Future<Map<String, Object?>> verificationStatus(
    Map<String, Object?> request,
  ) => _map('POST', '/v1/auth/verification-status', body: request);

  @override
  Future<Map<String, Object?>> resendVerification(
    Map<String, Object?> request,
  ) => _map('POST', '/v1/auth/resend-verification', body: request);

  @override
  Future<Map<String, Object?>> changeRegistrationEmail(
    Map<String, Object?> request,
  ) => _map('POST', '/v1/auth/change-registration-email', body: request);

  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) =>
      _map('POST', '/v1/auth/login', body: request);

  @override
  Future<void> requestPasswordReset(String email) =>
      _empty('POST', '/v1/auth/forgot-password', body: {'email': email});

  @override
  Future<void> resetPassword(String token, String password) => _empty(
    'POST',
    '/v1/auth/reset-password',
    body: {'token': token, 'password': password},
  );

  @override
  Future<Map<String, Object?>> enroll(Map<String, Object?> request) =>
      _map('POST', '/v1/devices/enroll', body: request);

  @override
  Future<Map<String, Object?>> refresh(String refreshToken) =>
      _map('POST', '/v1/auth/refresh', body: {'refreshToken': refreshToken});

  @override
  Future<void> logout(String accessToken) =>
      _empty('POST', '/v1/auth/logout', accessToken: accessToken);

  @override
  Future<List<Map<String, Object?>>> sessions(
    String accessToken, {
    int limit = 50,
    String? before,
    bool activeOnly = false,
  }) => _list(
    'GET',
    _query('/v1/sessions', {
      'limit': '$limit',
      'before': ?before,
      'activeOnly': '$activeOnly',
    }),
    accessToken: accessToken,
  );

  @override
  Future<Map<String, Object?>> sessionDetail(
    String accessToken,
    String sessionId,
  ) => _map('GET', '/v1/sessions/$sessionId', accessToken: accessToken);

  @override
  Future<Map<String, Object?>> lastLogin(String accessToken) =>
      _map('GET', '/v1/sessions/last-login', accessToken: accessToken);

  @override
  Future<List<Map<String, Object?>>> securityAudit(
    String accessToken, {
    int limit = 50,
    int? before,
  }) => _list(
    'GET',
    _query('/v1/security-audit', {
      'limit': '$limit',
      'before': ?before?.toString(),
    }),
    accessToken: accessToken,
  );

  @override
  Future<void> revokeSession(String accessToken, String sessionId) =>
      _empty('DELETE', '/v1/sessions/$sessionId', accessToken: accessToken);

  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) =>
      _list('GET', '/v1/devices', accessToken: accessToken);

  @override
  Future<void> updateFcmToken(
    String accessToken,
    String deviceId,
    String? fcmToken,
  ) => _empty(
    'POST',
    '/v1/devices/$deviceId/fcm-token',
    accessToken: accessToken,
    body: {'fcmToken': fcmToken},
  );

  @override
  Future<void> revokeDevice(String accessToken, String deviceId) =>
      _empty('DELETE', '/v1/devices/$deviceId', accessToken: accessToken);

  @override
  Future<void> removeSource(
    String accessToken,
    String deviceId, {
    required String password,
    required String idempotencyKey,
  }) async {
    await _send(
      'DELETE',
      '/v1/devices/${Uri.encodeComponent(deviceId)}',
      accessToken: accessToken,
      body: {'password': password},
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<void> removeCurrentSource(
    String accessToken,
    String deviceId, {
    required String password,
    required String idempotencyKey,
  }) async {
    final response = await _send(
      'DELETE',
      '/v1/devices/${Uri.encodeComponent(deviceId)}',
      accessToken: accessToken,
      body: {'password': password},
      idempotencyKey: idempotencyKey,
    );
    if (response.statusCode != 204) {
      throw const AccountApiException('MALFORMED_RESPONSE');
    }
  }

  Future<Map<String, Object?>> _map(
    String method,
    String path, {
    String? accessToken,
    Map<String, Object?>? body,
  }) async {
    final response = await _send(
      method,
      path,
      accessToken: accessToken,
      body: body,
    );
    if (response.body is! Map) _malformed();
    return Map<String, Object?>.from(response.body! as Map);
  }

  Future<List<Map<String, Object?>>> _list(
    String method,
    String path, {
    required String accessToken,
  }) async {
    final response = await _send(method, path, accessToken: accessToken);
    if (response.body is! List) _malformed();
    try {
      return (response.body! as List)
          .map((value) => Map<String, Object?>.from(value as Map))
          .toList(growable: false);
    } catch (_) {
      _malformed();
    }
  }

  Future<void> _empty(
    String method,
    String path, {
    String? accessToken,
    Map<String, Object?>? body,
  }) async {
    await _send(method, path, accessToken: accessToken, body: body);
  }

  Future<AccountHttpResponse> _send(
    String method,
    String path, {
    String? accessToken,
    Map<String, Object?>? body,
    String? idempotencyKey,
  }) async {
    try {
      final response = await _transport.send(
        AccountHttpRequest(
          method: method,
          path: path,
          headers: {
            'content-type': 'application/json',
            if (accessToken != null) 'authorization': 'Bearer $accessToken',
            'Idempotency-Key': ?idempotencyKey,
          },
          body: body,
        ),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      final bodyMap = response.body;
      final code = bodyMap is Map ? bodyMap['code'] : null;
      throw AccountApiException(
        code is String ? code : 'SERVICE_UNAVAILABLE',
        statusCode: response.statusCode,
      );
    } on AccountApiException {
      rethrow;
    } catch (_) {
      throw const AccountApiException('NETWORK_ERROR');
    }
  }

  Never _malformed() => throw const AccountApiException('MALFORMED_RESPONSE');

  String _query(String path, Map<String, String> values) =>
      '$path?${values.entries.map((entry) => '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}').join('&')}';
}
