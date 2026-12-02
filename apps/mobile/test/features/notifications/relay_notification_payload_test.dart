import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/notifications/domain/relay_notification_payload.dart';

void main() {
  Map<String, Object?> valid() => {
    'version': 1,
    'nativeId': 'n',
    'packageName': 'example.test',
    'appName': 'App',
    'title': 'Title',
    'text': 'Body',
    'timestamp': 123,
  };
  test('versioned notification round trips with strict bounded schema', () {
    final payload = RelayNotificationPayload.decode(
      utf8.encode(jsonEncode(valid())),
    );
    expect(payload.toJson(), valid());
    expect(() => payload.validateAt(DateTime.utc(2026)), throwsFormatException);
    for (final change in [
      {'version': 2},
      {'extra': 'secret'},
      {'timestamp': -1},
      {'packageName': ''},
      {'text': 'x' * 4097},
      {'nativeId': null},
    ]) {
      expect(
        () => RelayNotificationPayload.decode(
          utf8.encode(jsonEncode({...valid(), ...change})),
        ),
        throwsFormatException,
      );
    }
    expect(
      () => RelayNotificationPayload.decode(List.filled(6001, 65)),
      throwsFormatException,
    );
  });
}
