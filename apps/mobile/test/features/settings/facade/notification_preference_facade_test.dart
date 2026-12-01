import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/core/services/notification_service.dart';
import 'package:mirrorline/features/settings/base/notification_preference_store.dart';
import 'package:mirrorline/features/settings/facade/notification_preference_facade.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
// The platform interface is a transitive dependency of shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class MemoryStore extends NotificationPreferenceStore {
  String? value;
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<String?> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<void> write(String value) async {
    if (failWrite) throw StateError('write failed');
    this.value = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryStore store;
  late NotificationPreferenceFacade facade;

  setUp(() {
    store = MemoryStore();
    facade = NotificationPreferenceFacade(store: store);
  });

  test('defaults enabled and serializes updates across recreation', () async {
    final defaults = await facade.read();
    expect(defaults.calls, isTrue);
    expect(defaults.sms, isTrue);
    expect(defaults.mirroredApps, isTrue);
    expect(
      await Future.wait([
        facade.setEnabled(NotificationPreferenceKind.calls, false),
        facade.setEnabled(NotificationPreferenceKind.sms, false),
      ]),
      [true, true],
    );
    final restored = await NotificationPreferenceFacade(store: store).read();
    expect(restored.calls, isFalse);
    expect(restored.sms, isFalse);
    expect(restored.mirroredApps, isTrue);
  });

  test('failed writes keep persisted state and reads can be retried', () async {
    await facade.setEnabled(NotificationPreferenceKind.calls, false);
    store.failWrite = true;
    expect(
      await facade.setEnabled(NotificationPreferenceKind.calls, true),
      isFalse,
    );
    store.failRead = true;
    await expectLater(facade.read(), throwsStateError);
    store.failRead = false;
    expect((await facade.read()).calls, isFalse);
  });

  test('default store restores choices in a new facade', () async {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
    expect(
      await NotificationPreferenceFacade().setEnabled(
        NotificationPreferenceKind.sms,
        false,
      ),
      isTrue,
    );
    final restored = await NotificationPreferenceFacade().read();
    expect(restored.calls, isTrue);
    expect(restored.sms, isFalse);
    expect(restored.mirroredApps, isTrue);
  });

  test(
    'gates classified types and permits diagnostics on read failure',
    () async {
      await facade.setEnabled(NotificationPreferenceKind.calls, false);
      await facade.setEnabled(NotificationPreferenceKind.mirroredApps, false);
      final shown = <String?>[];
      final presenter = NotificationPresentationFacade(
        preferences: facade,
        show: ({required id, required title, required body, payload}) async {
          shown.add(payload?.type);
        },
      );
      Future<void> show(String? type) => presenter.show(
        id: 1,
        title: 'title',
        body: 'body',
        payload: type == null ? null : NotificationPayload(type: type),
      );
      await show('call');
      await show('sms');
      await show('mirrored_notification');
      store.failRead = true;
      await show('sms');
      await show('diagnostic');
      await show(null);
      expect(shown, ['sms', 'diagnostic', null]);
    },
  );

  test('sync notification entry point uses the preference gate', () async {
    await facade.setEnabled(NotificationPreferenceKind.calls, false);
    final shown = <String?>[];
    final presenter = NotificationPresentationFacade(
      preferences: facade,
      show: ({required id, required title, required body, payload}) async {
        shown.add(payload?.type);
      },
    );
    final container = ProviderContainer(
      overrides: [
        notificationPresentationFacadeProvider.overrideWithValue(presenter),
      ],
    );
    addTearDown(container.dispose);
    final sync = container.read(syncFacadeProvider.notifier);
    await sync.notify(
      id: 1,
      title: 'Call',
      body: 'Incoming',
      payload: const NotificationPayload(type: 'call'),
    );
    await sync.notify(
      id: 2,
      title: 'SMS',
      body: 'Incoming',
      payload: const NotificationPayload(type: 'sms'),
    );
    expect(shown, ['sms']);
  });
}
