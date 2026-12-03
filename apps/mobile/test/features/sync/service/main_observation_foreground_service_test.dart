import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/service/main_observation_foreground_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_receive_service.dart';

void main() {
  test('resume coalesces, pause fences and next resume retries', () async {
    final changes = StreamController<void>.broadcast(sync: true);
    final calls = <Completer<MainObservationCheckResult>>[];
    final guards = <bool Function()>[];
    final service = MainObservationForegroundService(
      changes: changes.stream,
      run: (guard) {
        guards.add(guard);
        final result = Completer<MainObservationCheckResult>();
        calls.add(result);
        return result.future;
      },
    );
    addTearDown(() async {
      service.dispose();
      await changes.close();
    });
    service.foreground(true);
    service.foreground(true);
    expect(calls, hasLength(1));
    expect(guards.single(), isTrue);
    service.foreground(false);
    expect(guards.single(), isFalse);
    service.foreground(true);
    expect(calls, hasLength(1));
    calls.first.complete(
      const MainObservationCheckResult(
        MainObservationCheckStatus.quiescent,
        1,
        0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(calls, hasLength(2));
    changes.add(null);
    expect(guards.last(), isFalse);
    calls.last.complete(
      const MainObservationCheckResult(
        MainObservationCheckStatus.blockedUnowned,
        1,
        0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(service.lastResult, isNull);
  });

  test('blockers remain explicit and disposal fences in-flight work', () async {
    final changes = StreamController<void>.broadcast(sync: true);
    final result = Completer<MainObservationCheckResult>();
    late bool Function() guard;
    final service = MainObservationForegroundService(
      changes: changes.stream,
      run: (current) {
        guard = current;
        return result.future;
      },
    );
    service.foreground(true);
    result.complete(
      const MainObservationCheckResult(
        MainObservationCheckStatus.blockedCallUpdate,
        1,
        0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      service.lastResult?.status,
      MainObservationCheckStatus.blockedCallUpdate,
    );
    service.dispose();
    expect(guard(), isFalse);
    await changes.close();
  });
}
