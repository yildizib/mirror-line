import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/home/service/home_feed_service.dart';
import 'package:mirrorline/features/home/ui_service/home_feed_provider.dart';
import 'package:mirrorline/features/notifications/domain/notification_event.dart';
import 'package:mirrorline/features/notifications/facade/notification_facade.dart';

class _Notifications extends StateNotifier<List<NotificationEvent>>
    implements NotificationFacade {
  _Notifications(super.state, this.events);
  final List<String> events;
  @override
  void clearSessionView() {
    events.add('clear');
    state = [];
  }

  @override
  void dispose() {
    events.add('dispose');
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Feed extends HomeFeedPaginated {
  _Feed(super.ref);
  @override
  Future<void> loadInitial() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('session clear is synchronous and reset replaces the cached facade', () {
    final events = <String>[];
    var creations = 0;
    final now = DateTime(2026);
    final notification = NotificationEvent(
      id: 'old',
      nativeId: '',
      packageName: 'app',
      encrypted: '',
      timestamp: now,
      createdAt: now,
    );
    final container = ProviderContainer(
      overrides: [
        homeFeedPaginatedProvider.overrideWith(_Feed.new),
        notificationFacadeProvider.overrideWith((ref) {
          creations++;
          final visible = creations == 1
              ? notification
              : NotificationEvent(
                  id: 'new',
                  nativeId: '',
                  packageName: 'app',
                  encrypted: '',
                  timestamp: now,
                  createdAt: now,
                );
          return _Notifications([visible], events);
        }),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(homeFeedNotificationsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(container.read(homeFeedNotificationsProvider).single.id, 'old');
    final actions = container.read(homeFeedSessionActionsProvider);
    actions.clear();
    expect(events, ['clear']);
    expect(container.read(homeFeedNotificationsProvider), isEmpty);
    actions.reset();
    expect(container.read(homeFeedNotificationsProvider).single.id, 'new');
    expect(creations, 2);
    expect(events.take(2), ['clear', 'dispose']);
  });
}
