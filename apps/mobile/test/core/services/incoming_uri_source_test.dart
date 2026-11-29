import 'dart:async';
import 'dart:io';

import 'package:app_links_platform_interface/app_links_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/services/incoming_uri_source.dart';

class FakeLinks extends AppLinksPlatform {
  Uri? initial;
  final events = StreamController<Uri>.broadcast();

  @override
  Future<Uri?> getInitialLink() async => initial;

  @override
  Stream<Uri> get uriLinkStream => events.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('forwards initial and live URIs without transforming them', () async {
    final previous = AppLinksPlatform.instance;
    final fake = FakeLinks();
    AppLinksPlatform.instance = fake;
    addTearDown(() async {
      await fake.events.close();
      AppLinksPlatform.instance = previous;
    });
    final source = PlatformIncomingUriSource();
    expect(await source.initialUri(), isNull);
    final initial = Uri.parse(
      'https://mirrorline.ibrahimyildiz.dev/v1/auth/verify-email?token=example',
    );
    final live = Uri.parse(
      'https://mirrorline.ibrahimyildiz.dev/v1/auth/reset-password?token=example',
    );
    fake.initial = initial;
    expect(await source.initialUri(), initial);
    final next = source.uriStream.first;
    fake.events.add(live);
    expect(await next, live);
  });

  test('Android declares only the two HTTPS verified paths', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:autoVerify="true"'));
    expect(manifest, contains('android:host="mirrorline.ibrahimyildiz.dev"'));
    expect(manifest, contains('android:path="/v1/auth/verify-email"'));
    expect(manifest, contains('android:path="/v1/auth/reset-password"'));
    expect(manifest, contains('android:scheme="https"'));
    expect(manifest, isNot(contains('android:scheme="http"')));
    expect(manifest, contains('android:name="flutter_deeplinking_enabled"'));
  });
}
