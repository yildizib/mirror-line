import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/base/source_pause_store.dart';
import 'package:mirrorline/features/sync/facade/source_pause_facade.dart';
// The platform interface is a transitive dependency of shared_preferences.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _FailingStore extends SourcePauseStore {
  bool failRead = false;
  bool failWrite = false;
  int? value;

  @override
  Future<int?> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<void> write(int? next) async {
    if (failWrite) throw StateError('write failed');
    value = next;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
  });

  test(
    'deadline survives facade recreation and expires at its deadline',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final first = SourcePauseFacade(now: () => now);
      expect(await first.pause(const Duration(minutes: 30)), isTrue);
      final recreated = SourcePauseFacade(now: () => now);
      expect(await recreated.read(), now.add(const Duration(minutes: 30)));
      now = now.add(const Duration(minutes: 30));
      expect(await recreated.read(), isNull);
    },
  );

  test('manual resume persists and rejects unsupported durations', () async {
    final facade = SourcePauseFacade();
    expect(await facade.pause(const Duration(minutes: 15)), isTrue);
    expect(await facade.pause(const Duration(minutes: 16)), isFalse);
    expect(await facade.read(), isNotNull);
    expect(await facade.resume(), isTrue);
    expect(await SourcePauseFacade().read(), isNull);
  });

  test(
    'read failures propagate and failed writes preserve the deadline',
    () async {
      final store = _FailingStore();
      final facade = SourcePauseFacade(store: store);
      expect(await facade.pause(const Duration(minutes: 15)), isTrue);
      final deadline = await facade.read();
      store.failWrite = true;
      expect(await facade.resume(), isFalse);
      expect(await facade.pause(const Duration(minutes: 30)), isFalse);
      expect(await facade.read(), deadline);
      store.failRead = true;
      await expectLater(facade.read(), throwsStateError);
      store.failRead = false;
      expect(await facade.read(), deadline);
    },
  );
  test(
    'pause waits for an in-flight event and suppresses subsequent events',
    () async {
      final facade = SourcePauseFacade(store: _FailingStore());
      final entered = Completer<void>();
      final release = Completer<void>();
      var calls = 0;
      final sending = facade.forwardIfActive(() async {
        calls++;
        entered.complete();
        await release.future;
        return true;
      });
      await entered.future;
      var saved = false;
      final pausing = facade.pause(const Duration(minutes: 15)).then((value) {
        saved = value;
        return value;
      });
      await Future<void>.delayed(Duration.zero);
      expect(saved, isFalse);
      release.complete();
      expect(await sending, isTrue);
      expect(await pausing, isTrue);
      expect(
        await facade.forwardIfActive(() async {
          calls++;
          return true;
        }),
        isFalse,
      );
      expect(calls, 1);
    },
  );
}
