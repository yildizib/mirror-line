import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/settings/base/notification_preference_store.dart';

final notificationPreferenceFacadeProvider =
    Provider<NotificationPreferenceFacade>(
      (ref) => NotificationPreferenceFacade(),
    );

final notificationPresentationFacadeProvider =
    Provider<NotificationPresentationFacade>(
      (ref) => NotificationPresentationFacade(
        preferences: ref.read(notificationPreferenceFacadeProvider),
      ),
    );

enum NotificationPreferenceKind { calls, sms, mirroredApps }

class NotificationPreferences {
  const NotificationPreferences({
    this.calls = true,
    this.sms = true,
    this.mirroredApps = true,
  });

  final bool calls;
  final bool sms;
  final bool mirroredApps;

  bool enabled(NotificationPreferenceKind kind) => switch (kind) {
    NotificationPreferenceKind.calls => calls,
    NotificationPreferenceKind.sms => sms,
    NotificationPreferenceKind.mirroredApps => mirroredApps,
  };

  NotificationPreferences withEnabled(
    NotificationPreferenceKind kind,
    bool value,
  ) => NotificationPreferences(
    calls: kind == NotificationPreferenceKind.calls ? value : calls,
    sms: kind == NotificationPreferenceKind.sms ? value : sms,
    mirroredApps: kind == NotificationPreferenceKind.mirroredApps
        ? value
        : mirroredApps,
  );

  Map<String, bool> toJson() => {
    'calls': calls,
    'sms': sms,
    'mirroredApps': mirroredApps,
  };
}

/// Preference operations share a queue so overlapping reads and writes observe
/// persisted state in order. Failed reads remain retryable.
class NotificationPreferenceFacade {
  NotificationPreferenceFacade({NotificationPreferenceStore? store})
    : _store = store ?? NotificationPreferenceStore();

  final NotificationPreferenceStore _store;
  Future<void> _tail = Future.value();

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<NotificationPreferences> _read() async {
    final raw = await _store.read();
    if (raw == null) return const NotificationPreferences();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return NotificationPreferences(
      calls: data['calls'] as bool? ?? true,
      sms: data['sms'] as bool? ?? true,
      mirroredApps: data['mirroredApps'] as bool? ?? true,
    );
  }

  Future<NotificationPreferences> read() => _enqueue(_read);

  Future<bool> setEnabled(NotificationPreferenceKind kind, bool value) =>
      _enqueue(() async {
        try {
          final updated = (await _read()).withEnabled(kind, value);
          await _store.write(jsonEncode(updated.toJson()));
          return true;
        } catch (_) {
          return false;
        }
      });
}

typedef ShowLocalNotification =
    Future<void> Function({
      required int id,
      required String title,
      required String body,
      NotificationPayload? payload,
    });

/// Applies presentation preferences without affecting event processing.
class NotificationPresentationFacade {
  NotificationPresentationFacade({
    required this.preferences,
    ShowLocalNotification? show,
  }) : _show = show ?? NotificationService.show;

  final NotificationPreferenceFacade preferences;
  final ShowLocalNotification _show;

  Future<void> show({
    required int id,
    required String title,
    required String body,
    NotificationPayload? payload,
  }) async {
    final kind = switch (payload?.type) {
      'call' => NotificationPreferenceKind.calls,
      'sms' => NotificationPreferenceKind.sms,
      'mirrored_notification' => NotificationPreferenceKind.mirroredApps,
      _ => null,
    };
    if (kind != null) {
      try {
        if (!(await preferences.read()).enabled(kind)) return;
      } catch (_) {
        // A previous opt-out must not be bypassed by a storage failure.
        return;
      }
    }
    await _show(id: id, title: title, body: body, payload: payload);
  }
}
