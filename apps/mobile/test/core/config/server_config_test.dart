import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/config/server_config.dart';

void main() {
  test('macOS sandbox permits outgoing API connections in every build', () {
    for (final name in ['DebugProfile', 'Release']) {
      final entitlements = File(
        'macos/Runner/$name.entitlements',
      ).readAsStringSync();
      for (final key in [
        'com.apple.security.app-sandbox',
        'com.apple.security.network.client',
      ]) {
        expect(entitlements, matches(RegExp('<key>$key</key>\\s*<true/>')));
      }
    }
  });

  Uri configFile(String name, {required bool requireHttps}) {
    final settings =
        jsonDecode(File('config/$name.json').readAsStringSync())
            as Map<String, dynamic>;
    return ServerConfig.resolve(
      scheme: settings['SERVER_SCHEME'] as String,
      host: settings['SERVER_HOST'] as String,
      port: settings['SERVER_PORT'] as String,
      requireHttps: requireHttps,
    );
  }

  test('production config uses the public HTTPS origin and port 443', () {
    final uri = configFile('production', requireHttps: true);
    expect(uri, Uri.parse('https://mirrorline.ibrahimyildiz.dev/'));
    expect(uri.port, 443);
  });

  test('local config uses HTTP on port 80', () {
    final uri = configFile('local', requireHttps: false);
    expect(uri, Uri.parse('http://localhost/'));
    expect(uri.port, 80);
    expect(
      () => configFile('local', requireHttps: true),
      throwsFormatException,
    );
  });

  test('build configuration resolves the selected environment', () {
    final expected = const String.fromEnvironment('EXPECTED_API_URL');
    expect(
      ServerConfig.baseUri,
      expected.isEmpty
          ? configFile('production', requireHttps: true)
          : Uri.parse(expected),
    );
  });

  test('local emulator and IPv6 loopback are supported', () {
    for (final host in ['10.0.2.2', '[::1]']) {
      final uri = ServerConfig.resolve(
        scheme: 'http',
        host: host,
        port: '80',
        requireHttps: false,
      );
      expect(uri, Uri.parse('http://$host/'));
    }
  });

  test('legacy endpoint override still applies HTTPS validation', () {
    Uri resolve(String override) => ServerConfig.resolve(
      scheme: 'https',
      host: 'mirrorline.ibrahimyildiz.dev',
      port: '443',
      legacyBaseUrl: override,
      requireHttps: true,
    );

    expect(
      resolve('https://example.test:8443'),
      Uri.parse('https://example.test:8443/'),
    );
    expect(() => resolve('http://example.test'), throwsFormatException);
  });

  test('invalid settings fail closed', () {
    for (final host in [
      '',
      'bad host',
      'host/path',
      'host:80',
      'a@host',
      'host?x',
      'host#x',
    ]) {
      expect(
        () => ServerConfig.resolve(
          scheme: 'https',
          host: host,
          port: '443',
          requireHttps: true,
        ),
        throwsFormatException,
      );
    }
    for (final port in ['', 'abc', '0', '-1', '65536']) {
      expect(
        () => ServerConfig.resolve(
          scheme: 'https',
          host: 'example.test',
          port: port,
          requireHttps: true,
        ),
        throwsFormatException,
      );
    }
    for (final value in [
      'ftp://example.test',
      'https://',
      'https://user@example.test',
      'https://example.test/api',
      'https://example.test/?query',
      'https://example.test/#fragment',
      'https://example.test:99999',
    ]) {
      expect(
        () => ServerConfig.validate(Uri.parse(value), requireHttps: true),
        throwsFormatException,
      );
    }
  });
}
