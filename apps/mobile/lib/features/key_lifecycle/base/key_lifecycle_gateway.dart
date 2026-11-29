import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';

abstract interface class KeyLifecycleGateway {
  Future<Map<String, Object?>> keys(String token);
  Future<Map<String, Object?>> peerKeys(String token, String deviceId);
  Future<Map<String, Object?>> propose(
    String token,
    Map<String, Object?> request,
  );
  Future<Map<String, Object?>> rotation(String token, String rotationId);
  Future<Map<String, Object?>> acknowledge(
    String token,
    String rotationId,
    Map<String, Object?> request,
  );
}

class HttpKeyLifecycleGateway implements KeyLifecycleGateway {
  HttpKeyLifecycleGateway(this._transport);
  final AccountHttpTransport _transport;

  @override
  Future<Map<String, Object?>> keys(String token) =>
      _send('GET', '/v1/keys', token);
  @override
  Future<Map<String, Object?>> peerKeys(String token, String deviceId) =>
      _send('GET', '/v1/keys/peers/${Uri.encodeComponent(deviceId)}', token);
  @override
  Future<Map<String, Object?>> propose(
    String token,
    Map<String, Object?> request,
  ) => _send('POST', '/v1/key-rotations', token, request);
  @override
  Future<Map<String, Object?>> rotation(String token, String rotationId) =>
      _send(
        'GET',
        '/v1/key-rotations/${Uri.encodeComponent(rotationId)}',
        token,
      );
  @override
  Future<Map<String, Object?>> acknowledge(
    String token,
    String rotationId,
    Map<String, Object?> request,
  ) => _send(
    'POST',
    '/v1/key-rotations/${Uri.encodeComponent(rotationId)}/acknowledgements',
    token,
    request,
  );

  Future<Map<String, Object?>> _send(
    String method,
    String path,
    String token, [
    Map<String, Object?>? body,
  ]) async {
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
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.body is Map) {
        return Map<String, Object?>.from(response.body! as Map);
      }
      final code = response.body is Map
          ? (response.body! as Map)['code']
          : null;
      throw KeyLifecycleException(
        code is String ? code : 'SERVICE_UNAVAILABLE',
      );
    } on KeyLifecycleException {
      rethrow;
    } catch (_) {
      throw const KeyLifecycleException('NETWORK_UNAVAILABLE');
    }
  }
}
