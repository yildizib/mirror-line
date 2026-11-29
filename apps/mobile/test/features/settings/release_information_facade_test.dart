import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/base/release_information_adapter.dart';
import 'package:mirrorline/features/settings/facade/release_information_facade.dart';

class FakeAdapter extends ReleaseInformationAdapter {
  String version = '1.2.3';
  Object? response = {
    'tag_name': 'v1.2.3',
    'draft': false,
    'prerelease': false,
  };
  Uri? opened;
  bool throws = false;

  @override
  Future<String> readInstalledVersion() async {
    if (throws) throw Exception();
    return version;
  }

  @override
  Future<Object?> readLatestRelease() async {
    if (throws) throw Exception();
    return response;
  }

  @override
  Future<bool> openRelease(Uri uri) async {
    if (throws) throw Exception();
    opened = uri;
    return true;
  }
}

void main() {
  late FakeAdapter adapter;
  late ReleaseInformationFacade facade;
  setUp(() {
    adapter = FakeAdapter();
    facade = ReleaseInformationFacade(adapter: adapter);
  });

  test('compares stable, prerelease and build versions', () async {
    for (final entry in {
      '1.2.3': ReleaseRelation.current,
      '1.2.3+42': ReleaseRelation.current,
      '1.2.3-rc.1+42': ReleaseRelation.available,
      '1.2.2': ReleaseRelation.available,
      '1.3.0': ReleaseRelation.installedNewer,
    }.entries) {
      final result = await facade.check(entry.key);
      expect(result.relation, entry.value, reason: entry.key);
      expect(result.latestVersion, '1.2.3');
    }
  });

  test('rejects invalid versions and invalid release responses', () async {
    for (final version in ['', 'v1.2.3', '01.2.3', '1.2.3-01', '1.2']) {
      adapter.version = version;
      expect(await facade.readInstalledVersion(), isNull);
      expect((await facade.check(version)).relation, ReleaseRelation.failed);
    }
    for (final response in [
      null,
      [],
      {'tag_name': 'v1.2.3'},
      {'tag_name': 'v1.2.3', 'draft': true, 'prerelease': false},
      {'tag_name': 'v1.2.3', 'draft': false, 'prerelease': true},
      {'tag_name': 'v1.2.3-rc.1', 'draft': false, 'prerelease': false},
      {'tag_name': 'v01.2.3', 'draft': false, 'prerelease': false},
      {'tag_name': '1.2.3', 'draft': false, 'prerelease': false},
    ]) {
      adapter.response = response;
      expect((await facade.check('1.0.0')).relation, ReleaseRelation.failed);
    }
  });

  test('opens only the fixed canonical release page', () async {
    expect(await facade.openRelease('1.2.3'), isTrue);
    expect(
      adapter.opened.toString(),
      'https://github.com/yildizib/mirror-line/releases/tag/v1.2.3',
    );
    adapter.opened = null;
    for (final version in ['v1.2.3', '1.2.3+1', '1.2.3/../../x']) {
      expect(await facade.openRelease(version), isFalse);
      expect(adapter.opened, isNull);
    }
  });

  test('maps adapter exceptions to safe failures', () async {
    adapter.throws = true;
    expect(await facade.readInstalledVersion(), isNull);
    expect((await facade.check('1.2.3')).relation, ReleaseRelation.failed);
    expect(await facade.openRelease('1.2.3'), isFalse);
  });

  test('rejects overly long versions and tags', () async {
    final longVersion = '${'1' * 129}.2.3';
    adapter.version = longVersion;
    expect(await facade.readInstalledVersion(), isNull);
    expect((await facade.check(longVersion)).relation, ReleaseRelation.failed);
    adapter.response = {
      'tag_name': 'v$longVersion',
      'draft': false,
      'prerelease': false,
    };
    expect((await facade.check('1.2.3')).relation, ReleaseRelation.failed);
    expect(await facade.openRelease(longVersion), isFalse);
  });
}
