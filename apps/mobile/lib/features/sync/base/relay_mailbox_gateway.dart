import 'package:mirrorline/features/account/base/account_http_transport.dart';

class RelayMailboxException implements Exception {
  const RelayMailboxException(this.code);

  final String code;
}

class RelayMailboxGateway {
  RelayMailboxGateway(this._transport);

  final AccountHttpTransport _transport;
  static const _path = '/v1/mailbox/envelopes';

  Future<Object?> send(String token, Map<String, Object?> envelope) =>
      _request('POST', _path, token, body: envelope);

  Future<Object?> pull(String token, {String? cursor, required int limit}) =>
      _request(
        'GET',
        Uri(
          path: _path,
          queryParameters: {'limit': '$limit', 'cursor': ?cursor},
        ).toString(),
        token,
      );

  Future<void> acknowledge(String token, String envelopeId) async {
    await _request(
      'POST',
      '$_path/${Uri.encodeComponent(envelopeId)}/ack',
      token,
    );
  }

  Future<Object?> _request(
    String method,
    String path,
    String token, {
    Map<String, Object?>? body,
  }) async {
    try {
      final response = await _transport.send(
        AccountHttpRequest(
          method: method,
          path: path,
          headers: {
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: body,
        ),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.body;
      }
      final code = response.body is Map ? (response.body as Map)['code'] : null;
      throw RelayMailboxException(
        code is String ? code : 'SERVICE_UNAVAILABLE',
      );
    } on RelayMailboxException {
      rethrow;
    } catch (_) {
      throw const RelayMailboxException('NETWORK_UNAVAILABLE');
    }
  }
}
