import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/base/release_information_adapter.dart';
import 'package:package_info_plus/package_info_plus.dart';

class FakeHeaders implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeResponse extends StreamView<List<int>> implements HttpClientResponse {
  FakeResponse(String body, {this.statusCode = 200, this.contentLength = -1})
    : super(Stream.value(utf8.encode(body)));

  @override
  final int statusCode;
  @override
  final int contentLength;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeRequest implements HttpClientRequest {
  FakeRequest(this.response);
  final Future<HttpClientResponse> response;
  @override
  final FakeHeaders headers = FakeHeaders();
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() => response;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeClient implements HttpClient {
  FakeClient(this.request);
  final FakeRequest request;
  Uri? uri;
  bool closed = false;
  bool forced = false;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    uri = url;
    return request;
  }

  @override
  void close({bool force = false}) {
    closed = true;
    forced = force;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('uses fixed public endpoint with redirects disabled', () async {
    final request = FakeRequest(
      Future.value(FakeResponse('{"tag_name":"v1.2.3"}')),
    );
    final client = FakeClient(request);
    final adapter = ReleaseInformationAdapter(clientFactory: () => client);
    expect(await adapter.readLatestRelease(), {'tag_name': 'v1.2.3'});
    expect(
      client.uri.toString(),
      'https://api.github.com/repos/yildizib/mirror-line/releases/latest',
    );
    expect(request.followRedirects, isFalse);
    expect(request.headers.values, {
      HttpHeaders.acceptHeader: 'application/vnd.github+json',
      HttpHeaders.userAgentHeader: 'MirrorLine',
    });
    expect(client.closed, isTrue);
    expect(client.forced, isTrue);
  });

  test('rejects errors, oversized and malformed responses', () async {
    for (final response in [
      FakeResponse('{}', statusCode: 302),
      FakeResponse('{}', contentLength: 100),
      FakeResponse('123456789'),
      FakeResponse('not json'),
    ]) {
      final client = FakeClient(FakeRequest(Future.value(response)));
      final adapter = ReleaseInformationAdapter(
        clientFactory: () => client,
        maxResponseBytes: 8,
      );
      expect(await adapter.readLatestRelease(), isNull);
      expect(client.forced, isTrue);
    }
  });

  test('deadline covers response and closes client', () async {
    final client = FakeClient(
      FakeRequest(Completer<HttpClientResponse>().future),
    );
    final adapter = ReleaseInformationAdapter(
      clientFactory: () => client,
      deadline: const Duration(milliseconds: 10),
    );
    expect(await adapter.readLatestRelease(), isNull);
    expect(client.forced, isTrue);
  });

  test('reads package metadata including valid build metadata', () async {
    for (final values in [
      ('1.2.3', '45', '1.2.3+45'),
      ('1.2.3+original', '45', '1.2.3+original'),
      ('1.2.3', 'bad build', '1.2.3'),
      ('1.2.3', '', '1.2.3'),
    ]) {
      PackageInfo.setMockInitialValues(
        appName: 'MirrorLine',
        packageName: 'io.github.yildizib.mirrorline',
        version: values.$1,
        buildNumber: values.$2,
        buildSignature: '',
      );
      expect(
        await ReleaseInformationAdapter().readInstalledVersion(),
        values.$3,
      );
    }
  });

  test('metadata lookup has a deadline', () async {
    final adapter = ReleaseInformationAdapter(
      installedVersion: () => Completer<String>().future,
      deadline: const Duration(milliseconds: 10),
    );
    await expectLater(
      adapter.readInstalledVersion(),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('release page launch has a deadline', () async {
    final adapter = ReleaseInformationAdapter(
      openUri: (_) => Completer<bool>().future,
      deadline: const Duration(milliseconds: 10),
    );
    await expectLater(
      adapter.openRelease(
        Uri.https('github.com', '/yildizib/mirror-line/releases/tag/v1.2.3'),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });
}
