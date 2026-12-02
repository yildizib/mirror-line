import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';

/// Re-resolve from scoped storage whenever history or session view changes.
final notificationDetailProvider = FutureProvider.autoDispose
    .family<NotificationEvent?, String>((ref, id) {
      ref.watch(notificationFacadeProvider);
      return ref.read(notificationFacadeProvider.notifier).loadById(id);
    });
