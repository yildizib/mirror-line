import 'package:mirrorline/features/settings/base/release_information_adapter.dart';
import 'package:pub_semver/pub_semver.dart';

enum ReleaseRelation { current, available, installedNewer, failed }

class ReleaseCheckResult {
  const ReleaseCheckResult(this.relation, {this.latestVersion});

  final ReleaseRelation relation;
  final String? latestVersion;
}

class ReleaseInformationFacade {
  ReleaseInformationFacade({ReleaseInformationAdapter? adapter})
    : _adapter = adapter ?? ReleaseInformationAdapter();

  final ReleaseInformationAdapter _adapter;

  static final _versionPattern = RegExp(
    r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)'
    r'(?:-((?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)'
    r'(?:\.(?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*))*))?'
    r'(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$',
  );
  static final _stableTagPattern = RegExp(
    r'^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$',
  );

  static Version? _parseVersion(String value) {
    if (value.length > 128 || !_versionPattern.hasMatch(value)) return null;
    try {
      return Version.parse(value.split('+').first);
    } on FormatException {
      return null;
    }
  }

  Future<String?> readInstalledVersion() async {
    try {
      final value = await _adapter.readInstalledVersion();
      return _parseVersion(value) == null ? null : value;
    } catch (_) {
      return null;
    }
  }

  Future<ReleaseCheckResult> check(String installedVersion) async {
    const failed = ReleaseCheckResult(ReleaseRelation.failed);
    final installed = _parseVersion(installedVersion);
    if (installed == null) return failed;
    try {
      final response = await _adapter.readLatestRelease();
      if (response is! Map ||
          response['draft'] != false ||
          response['prerelease'] != false) {
        return failed;
      }
      final tag = response['tag_name'];
      if (tag is! String ||
          tag.length > 128 ||
          !_stableTagPattern.hasMatch(tag)) {
        return failed;
      }
      final latestVersion = tag.substring(1);
      final latest = _parseVersion(latestVersion);
      if (latest == null) return failed;
      final comparison = installed.compareTo(latest);
      return ReleaseCheckResult(
        comparison < 0
            ? ReleaseRelation.available
            : comparison > 0
            ? ReleaseRelation.installedNewer
            : ReleaseRelation.current,
        latestVersion: latestVersion,
      );
    } catch (_) {
      return failed;
    }
  }

  Future<bool> openRelease(String stableVersion) async {
    if (stableVersion.length > 127 ||
        !_stableTagPattern.hasMatch('v$stableVersion') ||
        _parseVersion(stableVersion) == null) {
      return false;
    }
    try {
      return await _adapter.openRelease(
        Uri.https(
          'github.com',
          '/yildizib/mirror-line/releases/tag/v$stableVersion',
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
