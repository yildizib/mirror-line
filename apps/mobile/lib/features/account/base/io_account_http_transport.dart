import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';

/// Real HTTP boundary for account and lifecycle gateways.
///
/// Configure with `--dart-define=MIRRORLINE_API_BASE_URL=https://…`; no
/// implicit localhost/default endpoint is used in production builds.
class IoAccountHttpTransport implements AccountHttpTransport {
  IoAccountHttpTransport({
    Uri? baseUri,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _baseUri = _validateBaseUri(baseUri ?? _configuredBaseUri()),
       _client = client ?? HttpClient();

  final Uri _baseUri;
  final HttpClient _client;
  final Duration requestTimeout;
  var _closed = false;

  static Uri _configuredBaseUri() {
    const raw = String.fromEnvironment('MIRRORLINE_API_BASE_URL');
    final value = Uri.tryParse(raw);
    if (value == null) {
      throw const AccountApiException('INVALID_API_CONFIGURATION');
    }
    return _validateBaseUri(value);
  }

  static Uri _validateBaseUri(Uri value) {
    if (!value.hasScheme ||
        !value.hasAuthority ||
        value.userInfo.isNotEmpty ||
        value.hasQuery ||
        value.hasFragment ||
        (value.scheme != 'https' && value.scheme != 'http') ||
        (value.path.isNotEmpty && value.path != '/')) {
      throw const AccountApiException('INVALID_API_CONFIGURATION');
    }
    return value.replace(path: '/');
  }

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    if (_closed) throw const AccountApiException('TRANSPORT_CLOSED');
    final parsed = Uri.tryParse(request.path);
    if (parsed == null ||
        !request.path.startsWith('/') ||
        parsed.hasScheme ||
        parsed.hasAuthority ||
        parsed.hasFragment) {
      throw const AccountApiException('INVALID_API_PATH');
    }
    final uri = _baseUri.resolveUri(parsed);
    if (uri.scheme != _baseUri.scheme ||
        uri.host != _baseUri.host ||
        uri.port != _baseUri.port) {
      throw const AccountApiException('INVALID_API_PATH');
    }
    HttpClientRequest? outgoing;
    StreamSubscription<List<int>>? incoming;
    var cancelled = false;
    var completed = false;
    Future<AccountHttpResponse> perform() async {
      final opened = await _client.openUrl(request.method, uri);
      outgoing = opened;
      if (cancelled || _closed) {
        opened.abort();
        throw const AccountApiException('TRANSPORT_CLOSED');
      }
      opened.followRedirects = false;
      request.headers.forEach(opened.headers.set);
      if (request.body != null) {
        opened.headers.contentType = ContentType.json;
        opened.write(jsonEncode(request.body));
      }
      final response = await opened.close();
      if (cancelled || _closed) {
        opened.abort();
        throw const AccountApiException('TRANSPORT_CLOSED');
      }
      final bytes = BytesBuilder(copy: false);
      final received = Completer<List<int>>();
      incoming = response.listen(
        (chunk) {
          if (received.isCompleted) return;
          if (bytes.length + chunk.length > 1024 * 1024) {
            received.completeError(
              const AccountApiException('MALFORMED_RESPONSE'),
            );
          } else {
            bytes.add(chunk);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!received.isCompleted) received.completeError(error, stack);
        },
        onDone: () {
          if (!received.isCompleted) received.complete(bytes.takeBytes());
        },
        cancelOnError: true,
      );
      final text = utf8.decode(await received.future);
      return AccountHttpResponse(
        statusCode: response.statusCode,
        body: text.isEmpty ? null : jsonDecode(text),
      );
    }

    try {
      // One deadline bounds connection establishment, headers and the body.
      final response = await perform().timeout(requestTimeout);
      completed = true;
      return response;
    } on AccountApiException {
      rethrow;
    } on FormatException {
      throw const AccountApiException('MALFORMED_RESPONSE');
    } on SocketException {
      throw const AccountApiException('NETWORK_ERROR');
    } on HttpException {
      throw const AccountApiException('NETWORK_ERROR');
    } on TlsException {
      throw const AccountApiException('NETWORK_ERROR');
    } on TimeoutException {
      throw const AccountApiException('NETWORK_ERROR');
    } finally {
      if (!completed) {
        cancelled = true;
        outgoing?.abort();
        await incoming?.cancel();
      }
    }
  }

  void close({bool force = true}) {
    _closed = true;
    _client.close(force: force);
  }
}
