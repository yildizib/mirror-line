import 'dart:convert';

/// A bounded, versioned foreground notification. It contains no protocol keys.
class RelayNotificationPayload {
  const RelayNotificationPayload({
    required this.nativeId,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.timestamp,
  });

  static const messageType = 'mirrorline.notification.v1';
  final String nativeId;
  final String packageName;
  final String appName;
  final String title;
  final String text;
  final int timestamp;

  Map<String, Object?> toJson() => {
    'version': 1,
    'nativeId': nativeId,
    'packageName': packageName,
    'appName': appName,
    'title': title,
    'text': text,
    'timestamp': timestamp,
  };

  void validateAt(DateTime now) {
    final instant = DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true);
    final utc = now.toUtc();
    if (instant.isBefore(utc.subtract(const Duration(days: 7))) ||
        instant.isAfter(utc.add(const Duration(minutes: 5)))) {
      throw const FormatException('Notification timestamp unavailable');
    }
  }

  List<int> encode() {
    final value = utf8.encode(jsonEncode(toJson()));
    if (value.length > 6000) {
      throw const FormatException('Notification too large');
    }
    return value;
  }

  factory RelayNotificationPayload.decode(List<int> bytes) {
    if (bytes.length > 6000) {
      throw const FormatException('Notification too large');
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 7 ||
        !decoded.keys.toSet().containsAll({
          'version',
          'nativeId',
          'packageName',
          'appName',
          'title',
          'text',
          'timestamp',
        }) ||
        decoded['version'] != 1) {
      throw const FormatException('Invalid notification');
    }
    String field(String name, int maximum, {bool required = false}) {
      final value = decoded[name];
      if (value is! String ||
          value.length > maximum ||
          (required && value.isEmpty)) {
        throw const FormatException('Invalid notification');
      }
      return value;
    }

    final timestamp = decoded['timestamp'];
    if (timestamp is! int || timestamp < 0 || timestamp > 8640000000000000) {
      throw const FormatException('Invalid notification');
    }
    return RelayNotificationPayload(
      nativeId: field('nativeId', 512, required: true),
      packageName: field('packageName', 255, required: true),
      appName: field('appName', 256),
      title: field('title', 1024),
      text: field('text', 4096),
      timestamp: timestamp,
    );
  }

  factory RelayNotificationPayload.fromNative(Map<dynamic, dynamic> value) {
    final data = {
      'version': 1,
      'nativeId': value['id'],
      'packageName': value['packageName'],
      'appName': value['appName'],
      'title': value['title'],
      'text': value['text'],
      'timestamp': value['timestamp'],
    };
    return RelayNotificationPayload.decode(utf8.encode(jsonEncode(data)));
  }
}
