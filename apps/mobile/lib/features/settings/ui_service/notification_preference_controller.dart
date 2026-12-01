import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/facade/notification_preference_facade.dart';

export 'package:mirrorline/features/settings/facade/notification_preference_facade.dart'
    show NotificationPreferenceKind, NotificationPreferences;

final notificationPreferenceControllerProvider =
    Provider<NotificationPreferenceController>(
      (ref) => NotificationPreferenceController(
        ref.read(notificationPreferenceFacadeProvider),
      ),
    );

class NotificationPreferenceController {
  NotificationPreferenceController(this._facade);
  final NotificationPreferenceFacade _facade;
  Future<NotificationPreferences> read() => _facade.read();
  Future<bool> setEnabled(NotificationPreferenceKind kind, bool enabled) =>
      _facade.setEnabled(kind, enabled);
}
