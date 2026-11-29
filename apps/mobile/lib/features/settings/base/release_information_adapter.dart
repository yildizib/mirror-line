import 'dart:convert';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The only external operations used by the release information facade.
class ReleaseInformationAdapter {
  ReleaseInformationAdapter({
    HttpClient Function()? clientFactory,
    Future<String> Function()? installedVersion,
    Future<bool> Function(Uri)? openUri,
    this.deadline = const Duration(seconds: 10),
    this.maxResponseBytes = 65536,
  }) : _clientFactory = clientFactory ?? HttpClient.new,
       _installedVersion = installedVersion ?? _readPackageVersion,
       _openUri = openUri ?? _openAndroidUri;

  final HttpClient Function() _clientFactory;
  final Future<String> Function() _installedVersion;
  final Future<bool> Function(Uri) _openUri;
  final Duration deadline;
  final int maxResponseBytes;

  static final Uri latestReleaseUri = Uri.https(
    'api.github.com',
    '/repos/yildizib/mirror-line/releases/latest',
  );

  Future<String> readInstalledVersion() =>
      _installedVersion().timeout(deadline);

  /// Returns the decoded public response, never response error details.
  Future<Object?> readLatestRelease() async {
    final client = _clientFactory();
    try {
      return await (() async {
        final request = await client.getUrl(latestReleaseUri);
        request.followRedirects = false;
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/vnd.github+json',
        );
        request.headers.set(HttpHeaders.userAgentHeader, 'MirrorLine');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok ||
            response.contentLength > maxResponseBytes) {
          return null;
        }
        final bytes = <int>[];
        await for (final chunk in response) {
          if (bytes.length + chunk.length > maxResponseBytes) return null;
          bytes.addAll(chunk);
        }
        return jsonDecode(utf8.decode(bytes));
      })().timeout(deadline);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> openRelease(Uri uri) => _openUri(uri).timeout(deadline);

  static Future<String> _readPackageVersion() async {
    final info = await PackageInfo.fromPlatform();
    final version = info.version;
    final build = info.buildNumber;
    if (version.contains('+') ||
        build.length > 128 ||
        !RegExp(r'^[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*$').hasMatch(build)) {
      return version;
    }
    return '$version+$build';
  }

  static Future<bool> _openAndroidUri(Uri uri) async {
    if (!Platform.isAndroid) return false;
    try {
      await AndroidIntent(action: 'action_view', data: uri.toString()).launch();
      return true;
    } catch (_) {
      return false;
    }
  }
}
