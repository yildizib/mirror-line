import 'package:flutter/foundation.dart';

/// Build-time configuration shared by all MirrorLine API gateways.
class ServerConfig {
  const ServerConfig._();

  static Uri get baseUri => resolve(
    scheme: const String.fromEnvironment(
      'SERVER_SCHEME',
      defaultValue: 'https',
    ),
    host: const String.fromEnvironment(
      'SERVER_HOST',
      defaultValue: 'mirrorline.ibrahimyildiz.dev',
    ),
    port: const String.fromEnvironment('SERVER_PORT', defaultValue: '443'),
    legacyBaseUrl: const String.fromEnvironment('MIRRORLINE_API_BASE_URL'),
    requireHttps: kReleaseMode,
  );

  static Uri resolve({
    required String scheme,
    required String host,
    required String port,
    String legacyBaseUrl = '',
    required bool requireHttps,
  }) {
    if (legacyBaseUrl.isNotEmpty) {
      return validate(Uri.parse(legacyBaseUrl), requireHttps: requireHttps);
    }
    final portNumber = int.tryParse(port);
    if (portNumber == null || portNumber < 1 || portNumber > 65535) {
      throw const FormatException('Invalid API configuration');
    }
    if (host.isEmpty ||
        host.contains(RegExp(r'[\s/@?#%\\]')) ||
        (host.contains(':') && !(host.startsWith('[') && host.endsWith(']')))) {
      throw const FormatException('Invalid API configuration');
    }
    final uri = Uri.parse('$scheme://$host:$portNumber/');
    return validate(uri, requireHttps: requireHttps);
  }

  static Uri validate(Uri uri, {required bool requireHttps}) {
    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.host.contains(RegExp(r'[\s%]')) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535 ||
        (uri.scheme != 'https' && (requireHttps || uri.scheme != 'http')) ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('Invalid API configuration');
    }
    return uri.replace(path: '/');
  }
}
