import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';

void main() {
  test(
    'change registration email posts the credential-gated request',
    () async {
      final transport = _RecordingTransport([
        const AccountHttpResponse(
          statusCode: 200,
          body: {'sent': true, 'retryAfterSeconds': 60},
        ),
      ]);
      final gateway = HttpAccountApiGateway(transport);
      const body = {
        'email': 'old@example.com',
        'password': 'secret',
        'newEmail': 'new@example.com',
      };
      await gateway.changeRegistrationEmail(body);
      final request = transport.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/v1/auth/change-registration-email');
      expect(request.body, body);
      expect(request.headers.containsKey('authorization'), isFalse);
    },
  );

  test('verification endpoints post credentials to contract paths', () async {
    final transport = _RecordingTransport([
      const AccountHttpResponse(
        statusCode: 200,
        body: {'verified': false, 'expired': false, 'retryAfterSeconds': 30},
      ),
      const AccountHttpResponse(
        statusCode: 200,
        body: {'sent': true, 'retryAfterSeconds': 60},
      ),
    ]);
    final gateway = HttpAccountApiGateway(transport);
    const credentials = {'email': 'person@example.com', 'password': 'password'};
    await gateway.verificationStatus(credentials);
    await gateway.resendVerification(credentials);
    expect(transport.requests.map((r) => r.method), ['POST', 'POST']);
    expect(transport.requests.map((r) => r.path), [
      '/v1/auth/verification-status',
      '/v1/auth/resend-verification',
    ]);
    for (final request in transport.requests) {
      expect(request.body, credentials);
      expect(request.headers.containsKey('authorization'), isFalse);
    }
  });

  test(
    'security history requests use contract paths, query, and bearer',
    () async {
      final transport = _RecordingTransport([
        const AccountHttpResponse(statusCode: 200, body: []),
        const AccountHttpResponse(
          statusCode: 200,
          body: {
            'sessionId': 'session-1',
            'deviceId': 'device-1',
            'issuedAt': '2026-11-24T00:00:00Z',
            'expiresAt': '2026-12-24T00:00:00Z',
            'status': 'ACTIVE',
          },
        ),
        const AccountHttpResponse(
          statusCode: 200,
          body: {'occurredAt': null, 'deviceId': null},
        ),
        const AccountHttpResponse(statusCode: 200, body: []),
      ]);
      final gateway = HttpAccountApiGateway(transport);

      await gateway.sessions(
        'access token',
        limit: 25,
        before: 'session cursor',
        activeOnly: true,
      );
      await gateway.sessionDetail('access token', 'session-1');
      await gateway.lastLogin('access token');
      await gateway.securityAudit('access token', limit: 10, before: 42);

      expect(transport.requests.map((request) => request.method), [
        'GET',
        'GET',
        'GET',
        'GET',
      ]);
      expect(
        transport.requests[0].path,
        '/v1/sessions?limit=25&before=session+cursor&activeOnly=true',
      );
      expect(transport.requests[1].path, '/v1/sessions/session-1');
      expect(transport.requests[2].path, '/v1/sessions/last-login');
      expect(
        transport.requests[3].path,
        '/v1/security-audit?limit=10&before=42',
      );
      for (final request in transport.requests) {
        expect(request.headers['authorization'], 'Bearer access token');
      }
    },
  );

  test('gateway maps malformed lists and stable HTTP failures', () async {
    final malformed = HttpAccountApiGateway(
      _RecordingTransport([
        const AccountHttpResponse(statusCode: 200, body: {}),
      ]),
    );
    final denied = HttpAccountApiGateway(
      _RecordingTransport([
        const AccountHttpResponse(
          statusCode: 404,
          body: {'code': 'AUTH_SESSION_EXPIRED'},
        ),
      ]),
    );

    await expectLater(
      malformed.securityAudit('token'),
      throwsA(
        isA<AccountApiException>().having(
          (error) => error.code,
          'code',
          'MALFORMED_RESPONSE',
        ),
      ),
    );
    await expectLater(
      denied.sessionDetail('token', 'missing'),
      throwsA(
        isA<AccountApiException>()
            .having((error) => error.code, 'code', 'AUTH_SESSION_EXPIRED')
            .having((error) => error.statusCode, 'status', 404),
      ),
    );
  });
}

class _RecordingTransport implements AccountHttpTransport {
  _RecordingTransport(this._responses);

  final List<AccountHttpResponse> _responses;
  final List<AccountHttpRequest> requests = [];

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    return _responses.removeAt(0);
  }
}
