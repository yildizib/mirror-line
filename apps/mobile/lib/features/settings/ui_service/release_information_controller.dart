import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/facade/release_information_facade.dart';

final releaseInformationFacadeProvider = Provider<ReleaseInformationFacade>(
  (ref) => ReleaseInformationFacade(),
);

enum ReleaseInformationStatus {
  loading,
  unavailable,
  ready,
  checking,
  current,
  installedNewer,
  available,
  deferred,
  failed,
}

/// Owns only the state of one visit to the release information screen.
class ReleaseInformationController extends ChangeNotifier {
  ReleaseInformationController(this._facade);

  final ReleaseInformationFacade _facade;
  ReleaseInformationStatus status = ReleaseInformationStatus.loading;
  String? installedVersion;
  String? latestVersion;
  final Set<String> _deferredVersions = {};
  bool opening = false;
  bool openFailed = false;
  bool _disposed = false;
  bool _loading = false;

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (_disposed ||
        _loading ||
        (status != ReleaseInformationStatus.loading &&
            status != ReleaseInformationStatus.unavailable)) {
      return;
    }
    _loading = true;
    status = ReleaseInformationStatus.loading;
    _publish();
    String? version;
    try {
      version = await _facade.readInstalledVersion();
    } catch (_) {
      // A missing version cannot be represented as a verified result.
    }
    if (_disposed) return;
    _loading = false;
    installedVersion = version?.trim().isEmpty == true ? null : version;
    status = installedVersion == null
        ? ReleaseInformationStatus.unavailable
        : ReleaseInformationStatus.ready;
    _publish();
  }

  Future<void> check() async {
    final installed = installedVersion;
    if (_disposed ||
        installed == null ||
        status == ReleaseInformationStatus.checking ||
        opening) {
      return;
    }
    status = ReleaseInformationStatus.checking;
    latestVersion = null;
    openFailed = false;
    _publish();
    ReleaseCheckResult? result;
    try {
      result = await _facade.check(installed);
    } catch (_) {
      // Network and parsing failures are never a current-version result.
    }
    if (_disposed) return;
    latestVersion = result?.latestVersion;
    status = switch (result?.relation) {
      ReleaseRelation.current => ReleaseInformationStatus.current,
      ReleaseRelation.installedNewer => ReleaseInformationStatus.installedNewer,
      ReleaseRelation.available when latestVersion?.isNotEmpty == true =>
        _deferredVersions.contains(latestVersion)
            ? ReleaseInformationStatus.deferred
            : ReleaseInformationStatus.available,
      _ => ReleaseInformationStatus.failed,
    };
    _publish();
  }

  void later(String version) {
    if (_disposed ||
        opening ||
        status != ReleaseInformationStatus.available ||
        latestVersion != version) {
      return;
    }
    _deferredVersions.add(version);
    status = ReleaseInformationStatus.deferred;
    openFailed = false;
    _publish();
  }

  Future<void> openRelease(String version) async {
    if (_disposed ||
        opening ||
        status != ReleaseInformationStatus.available ||
        latestVersion != version) {
      return;
    }
    opening = true;
    openFailed = false;
    _publish();
    var opened = false;
    try {
      opened = await _facade.openRelease(version);
    } catch (_) {
      // Surface launch failures without claiming an update was installed.
    }
    if (_disposed) return;
    opening = false;
    openFailed = !opened;
    _publish();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
