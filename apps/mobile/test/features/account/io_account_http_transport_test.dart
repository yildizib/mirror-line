import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/config/server_config.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';

void main() {
  test('default transport uses shared origin', () async {
    final client = _DelayedClient();
    final transport = IoAccountHttpTransport(
      client: client,
      requestTimeout: const Duration(milliseconds: 20),
    );
    addTearDown(transport.close);
    await expectLater(
      transport.send(const AccountHttpRequest(method: 'GET', path: '/v1')),
      throwsA(isA<AccountApiException>()),
    );
    expect(client.lastUrl, ServerConfig.baseUri.resolve('/v1'));
  });

  test('invalid explicit endpoint preserves typed configuration failure', () {
    expect(
      () => IoAccountHttpTransport(
        baseUri: Uri.parse('https://example.test/api'),
      ),
      throwsA(
        isA<AccountApiException>().having(
          (error) => error.code,
          'code',
          'INVALID_API_CONFIGURATION',
        ),
      ),
    );
  });

  Future<HttpServer> server(Future<void> Function(HttpRequest) handler) async {
    final value = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    value.listen(handler);
    addTearDown(value.close);
    return value;
  }

  test(
    'sends method path headers and JSON body to configured server',
    () async {
      final value = await server((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/v1/sessions');
        expect(request.headers.value('authorization'), 'Bearer token');
        expect(request.headers.contentType?.mimeType, 'application/json');
        expect(jsonDecode(await utf8.decoder.bind(request).join()), {
          'active': true,
        });
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"ok":true}');
        await request.response.close();
      });
      final transport = IoAccountHttpTransport(
        baseUri: Uri.parse('http://${value.address.address}:${value.port}/'),
      );
      addTearDown(transport.close);
      final response = await transport.send(
        const AccountHttpRequest(
          method: 'POST',
          path: '/v1/sessions',
          headers: {'authorization': 'Bearer token'},
          body: {'active': true},
        ),
      );
      expect(response.statusCode, 200);
      expect(response.body, {'ok': true});
    },
  );

  test('preserves HTTP failures and rejects malformed response JSON', () async {
    final value = await server((request) async {
      request.response.statusCode = 401;
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"code":"AUTH_REQUIRED"}');
      await request.response.close();
    });
    final transport = IoAccountHttpTransport(
      baseUri: Uri.parse('http://${value.address.address}:${value.port}/'),
    );
    addTearDown(transport.close);
    expect(
      (await transport.send(
        const AccountHttpRequest(method: 'GET', path: '/v1/x'),
      )).statusCode,
      401,
    );
  });

  test('rejects malformed JSON, closed transport and invalid path', () async {
    final value = await server((request) async {
      request.response.write('{bad');
      await request.response.close();
    });
    final transport = IoAccountHttpTransport(
      baseUri: Uri.parse('http://${value.address.address}:${value.port}/'),
    );
    await expectLater(
      transport.send(const AccountHttpRequest(method: 'GET', path: '/bad')),
      throwsA(isA<AccountApiException>()),
    );
    await expectLater(
      transport.send(const AccountHttpRequest(method: 'GET', path: 'bad')),
      throwsA(isA<AccountApiException>()),
    );
    transport.close();
    await expectLater(
      transport.send(const AccountHttpRequest(method: 'GET', path: '/x')),
      throwsA(isA<AccountApiException>()),
    );
  });

  test(
    'invalid UTF-8 and oversized bodies are typed malformed responses',
    () async {
      final value = await server((request) async {
        request.response.add(
          request.uri.path == '/utf8'
              ? [0xff, 0xfe]
              : List<int>.filled(1024 * 1024 + 1, 32),
        );
        await request.response.close();
      });
      final transport = IoAccountHttpTransport(
        baseUri: Uri.parse('http://${value.address.address}:${value.port}/'),
      );
      addTearDown(transport.close);
      for (final path in ['/utf8', '/oversized']) {
        await expectLater(
          transport.send(AccountHttpRequest(method: 'GET', path: path)),
          throwsA(
            isA<AccountApiException>().having(
              (error) => error.code,
              'code',
              'MALFORMED_RESPONSE',
            ),
          ),
        );
      }
    },
  );

  test(
    'origin-changing paths are rejected before sending credentials',
    () async {
      final client = _DelayedClient();
      final transport = IoAccountHttpTransport(
        baseUri: Uri.parse('https://api.example/'),
        client: client,
      );
      addTearDown(transport.close);
      for (final path in [
        '//evil.example/v1',
        'https://evil.example/v1',
        '/v1#secret',
      ]) {
        await expectLater(
          transport.send(
            AccountHttpRequest(
              method: 'GET',
              path: path,
              headers: const {'authorization': 'Bearer private'},
            ),
          ),
          throwsA(
            isA<AccountApiException>().having(
              (error) => error.code,
              'code',
              'INVALID_API_PATH',
            ),
          ),
        );
      }
      expect(client.opens, 0);
    },
  );

  test(
    'connection deadline aborts a request that opens after timeout',
    () async {
      final client = _DelayedClient();
      final transport = IoAccountHttpTransport(
        baseUri: Uri.parse('https://api.example/'),
        client: client,
        requestTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(transport.close);
      await expectLater(
        transport.send(const AccountHttpRequest(method: 'GET', path: '/v1')),
        throwsA(
          isA<AccountApiException>().having(
            (error) => error.code,
            'code',
            'NETWORK_ERROR',
          ),
        ),
      );
      expect(client.opens, 1);
      final request = _LateRequest();
      client.pending.complete(request);
      await request.aborted.future;
      expect(request.otherCalls, 0);
    },
  );

  test('redirects are returned without forwarding the bearer', () async {
    var destinationRequests = 0;
    final destination = await server((request) async {
      destinationRequests++;
      await request.response.close();
    });
    final origin = await server((request) async {
      request.response.statusCode = 302;
      request.response.headers.set(
        HttpHeaders.locationHeader,
        'http://${destination.address.address}:${destination.port}/stolen',
      );
      await request.response.close();
    });
    final transport = IoAccountHttpTransport(
      baseUri: Uri.parse('http://${origin.address.address}:${origin.port}/'),
    );
    addTearDown(transport.close);
    final response = await transport.send(
      const AccountHttpRequest(
        method: 'GET',
        path: '/redirect',
        headers: {'authorization': 'Bearer private'},
      ),
    );
    expect(response.statusCode, 302);
    expect(destinationRequests, 0);
  });
}

class _DelayedClient implements HttpClient {
  final pending = Completer<HttpClientRequest>();
  int opens = 0;
  Uri? lastUrl;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    opens++;
    lastUrl = url;
    return pending.future;
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LateRequest implements HttpClientRequest {
  final aborted = Completer<void>();
  int otherCalls = 0;
  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (!aborted.isCompleted) aborted.complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    otherCalls++;
    return super.noSuchMethod(invocation);
  }
}
