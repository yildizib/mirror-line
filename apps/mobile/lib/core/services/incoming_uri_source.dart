import 'package:app_links/app_links.dart';

/// Raw OS-delivered URIs. Consumers must validate every URI before use.
abstract interface class IncomingUriSource {
  Future<Uri?> initialUri();

  /// May also deliver the initial URI; consumers should handle duplicates.
  Stream<Uri> get uriStream;
}

/// Receives native app/universal links without logging or storing them.
class PlatformIncomingUriSource implements IncomingUriSource {
  PlatformIncomingUriSource() : _links = AppLinks();

  final AppLinks _links;

  @override
  Future<Uri?> initialUri() => _links.getInitialLink();

  @override
  Stream<Uri> get uriStream => _links.uriLinkStream;
}
